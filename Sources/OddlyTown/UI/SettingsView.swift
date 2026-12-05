import SwiftUI
import AppKit
import OddlyTownCore

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Open at login", isOn: openAtLoginBinding)
                    .disabled(model.loginItem == .unavailable)
                Text(loginItemNote)
                    .font(.caption).foregroundStyle(.secondary)
                if model.loginItem == .needsApproval {
                    Button("Open Login Items Settings…") { model.onOpenLoginItemsSettings?() }
                }
            }

            Section("Town window") {
                LabeledContent("Size") {
                    HStack {
                        // Whole-number steps (2×–6×) keep the pixel art sharp.
                        Slider(value: $model.settings.windowWidth,
                               in: AppSettings.minWidth...AppSettings.maxWidth, step: AppSettings.artWidth)
                        Text("\(model.settings.pixelScale)× · \(Int(model.settings.windowWidth)) × \(Int(model.settings.windowHeight))")
                            .monospacedDigit().foregroundStyle(.secondary)
                            .frame(width: 120, alignment: .trailing)
                    }
                }
                Picker("Position", selection: $model.settings.corner) {
                    ForEach(cornerChoices, id: \.self) { Text($0.displayName).tag($0) }
                }
                Button("Reset Position") { model.onResetPosition?() }
                Toggle("Show town", isOn: $model.settings.townVisible)
                Toggle("Float above other windows", isOn: $model.settings.floatAboveWindows)
                Toggle("Also show over full-screen apps", isOn: $model.settings.showOverFullScreenApps)
                Toggle("Click-through (clicks pass to apps underneath)", isOn: $model.settings.clickThrough)
                Toggle("Animations", isOn: $model.settings.animationsEnabled)
                Picker("Seasons", selection: $model.settings.seasons) {
                    ForEach(SeasonSetting.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Text(seasonNote)
                    .font(.caption).foregroundStyle(.secondary)
                if model.reducesMotion {
                    Text("Reduce Motion is on in System Settings, so clouds, trees, smoke and fireflies hold still. Residents still go about their day.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Double-click the town, or use the menu bar, to open Town Mode for a closer look and decorating.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Activity") {
                Toggle("Let the apps I use shape the town", isOn: trackingBinding)
                Text("""
                When on, Oddly Town notes which app is in front and sorts it into Development, \
                Creative, Productivity, Entertainment or Other. Only the total time per category \
                is saved, on this Mac. It never reads window contents, websites, keystrokes or the screen, \
                and nothing is sent anywhere.
                """)
                .font(.caption).foregroundStyle(.secondary)
                Button("Reset Activity History…") { model.onResetActivity?() }
                Picker("Next buildings", selection: chosenThemeBinding) {
                    Text("From the apps I use").tag(TownTheme?.none)
                    Divider()
                    ForEach(TownTheme.allCases, id: \.self) { Text($0.displayName).tag(TownTheme?.some($0)) }
                }
                Text(model.settings.activityTrackingEnabled || model.chosenTheme != nil
                     ? "From Level 4 a building goes up behind town each level. Pick a theme to build that one from now on; buildings already up stay as they are."
                     : "With app tracking off, new buildings behind town are farmland. Pick a theme to build that one instead; buildings already up stay as they are.")
                .font(.caption).foregroundStyle(.secondary)
            }

            Section("Data") {
                LabeledContent("Stored in") {
                    Text(model.dataDirectory.path).font(.caption).textSelection(.enabled)
                }
                HStack {
                    Button("Show in Finder") { NSWorkspace.shared.open(model.dataDirectory) }
                    Button("Reset Town…") { model.onResetTown?() }
                }
            }

            Section {
                Text("Oddly Town \(OddlyTownVersion.current)\(model.isDeveloper ? " · developer mode" : "")")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 720)
    }

    private var cornerChoices: [ScreenCorner] {
        ScreenCorner.allCases.filter { $0 != .custom || model.settings.corner == .custom }
    }

    private var seasonNote: String {
        let now = model.status.isDemo ? "\(model.status.season.displayName) (Demo)" : model.status.season.displayName
        switch model.settings.seasons {
        case .automatic:
            let guess = Hemisphere.guess(from: .current) == .southern ? "southern" : "northern"
            return "Now: \(now). The town follows the calendar for the \(guess) hemisphere, guessed from your time zone."
        case .northern, .southern:
            return "Now: \(now)."
        case .off:
            return "The town stays in summer all year."
        }
    }

    private var openAtLoginBinding: Binding<Bool> {
        Binding(
            get: { model.loginItem == .on || model.loginItem == .needsApproval },
            set: { model.onSetOpenAtLogin?($0) }
        )
    }

    private var loginItemNote: String {
        switch model.loginItem {
        case .on: return "The town starts with your Mac, so it keeps growing without you having to open it."
        case .off: return "Start Oddly Town automatically when you log in, so the town keeps growing without you having to open it."
        case .needsApproval: return "Waiting for your OK in System Settings → General → Login Items."
        case .unavailable: return "Available when running Oddly Town.app (not swift run)."
        }
    }

    private var chosenThemeBinding: Binding<TownTheme?> {
        Binding(
            get: { model.chosenTheme },
            set: { model.onChooseTheme?($0) }
        )
    }

    /// Turning tracking on goes through the controller so it can ask for consent first.
    private var trackingBinding: Binding<Bool> {
        Binding(
            get: { model.settings.activityTrackingEnabled },
            set: { model.onRequestTracking?($0) }
        )
    }
}
