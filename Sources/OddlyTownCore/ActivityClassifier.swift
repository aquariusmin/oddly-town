import Foundation

/// Maps a bundle identifier to an `ActivityCategory`.
///
/// Lookup order: user overrides → exact defaults → prefix defaults → `.other`.
/// Matching is case-insensitive. Edit the tables below to change default classification;
/// users can override per bundle ID via `AppSettings.categoryOverrides`.
public struct ActivityClassifier: Sendable {
    public static let defaultExact: [String: ActivityCategory] = [
        // Development
        "com.apple.dt.xcode": .development,
        "com.microsoft.vscode": .development,
        "com.microsoft.vscodeinsiders": .development,
        "com.todesktop.230313mzl4w4u92": .development, // Cursor
        "dev.zed.zed": .development,
        "com.sublimetext.4": .development,
        "com.panic.nova": .development,
        "com.apple.terminal": .development,
        "com.googlecode.iterm2": .development,
        "com.github.wez.wezterm": .development,
        "net.kovidgoyal.kitty": .development,
        "dev.warp.warp-stable": .development,
        "com.mitchellh.ghostty": .development,
        "com.github.githubclient": .development,
        "com.axosoft.gitkraken": .development,
        "com.docker.docker": .development,
        "com.postmanlabs.mac": .development,
        "com.tinyapp.tableplus": .development,

        // Creative
        "com.figma.desktop": .creative,
        "com.bohemiancoding.sketch3": .creative,
        "com.pixelmatorteam.pixelmator.x": .creative,
        "com.pixelmatorteam.pixelmator.pro": .creative,
        "com.apple.photos": .creative,
        "com.apple.finalcut": .creative,
        "com.apple.logic10": .creative,
        "com.apple.garageband10": .creative,
        "com.apple.imovieapp": .creative,
        "com.blackmagic-design.davinciresolve": .creative,
        "org.blenderfoundation.blender": .creative,
        "com.lunarg.aseprite": .creative,
        "com.aseprite.aseprite": .creative,

        // Productivity
        "com.adobe.acrobat.pro": .productivity,
        "com.adobe.reader": .productivity,
        "com.microsoft.word": .productivity,
        "com.microsoft.excel": .productivity,
        "com.microsoft.powerpoint": .productivity,
        "com.microsoft.outlook": .productivity,
        "com.microsoft.onenote.mac": .productivity,
        "com.microsoft.teams2": .productivity,
        "notion.id": .productivity,
        "md.obsidian": .productivity,
        "com.apple.notes": .productivity,
        "com.apple.mail": .productivity,
        "com.apple.ical": .productivity,
        "com.apple.reminders": .productivity,
        "com.apple.preview": .productivity,
        "com.tinyspeck.slackmacgap": .productivity,
        "us.zoom.xos": .productivity,
        "com.culturedcode.thingsmac": .productivity,
        "com.linear": .productivity,
        "com.readdle.smartemail-mac": .productivity,

        // Entertainment
        "com.apple.music": .entertainment,
        "com.apple.tv": .entertainment,
        "com.apple.podcasts": .entertainment,
        "com.spotify.client": .entertainment,
        "com.valvesoftware.steam": .entertainment,
        "com.hnc.discord": .entertainment,
        "com.colliderli.iina": .entertainment,
        "org.videolan.vlc": .entertainment,
        "com.epicgames.epicgameslauncher": .entertainment,
    ]

    public static let defaultPrefixes: [(prefix: String, category: ActivityCategory)] = [
        ("com.apple.dt.", .development),
        ("com.jetbrains.", .development),
        ("com.adobe.", .creative),
        ("com.seriflabs.", .creative),
        ("com.apple.iwork.", .productivity),
        ("com.blizzard.", .entertainment),
        ("com.riotgames.", .entertainment),
    ]

    /// Bundle ID → activity kind (picks the town theme). Independent of the category table
    /// above, which keeps deciding the activity buildings.
    public static let defaultKinds: [String: ActivityKind] = [
        // Work: documents, mail, work chat, meetings
        "com.microsoft.word": .work, "com.microsoft.excel": .work, "com.microsoft.powerpoint": .work,
        "com.microsoft.outlook": .work, "com.microsoft.teams": .work, "com.microsoft.teams2": .work,
        "com.apple.mail": .work, "com.tinyspeck.slackmacgap": .work, "us.zoom.xos": .work,
        "cisco-systems.spark": .work, "com.adobe.acrobat.pro": .work, "com.adobe.reader": .work,
        "com.readdle.smartemail-mac": .work,

        // Code
        "com.microsoft.vscode": .code, "com.microsoft.vscodeinsiders": .code,
        "com.todesktop.230313mzl4w4u92": .code, // Cursor
        "dev.zed.zed": .code, "com.sublimetext.4": .code, "com.panic.nova": .code,
        "com.google.android.studio": .code, "com.apple.terminal": .code, "com.googlecode.iterm2": .code,
        "com.github.wez.wezterm": .code, "net.kovidgoyal.kitty": .code, "dev.warp.warp-stable": .code,
        "com.mitchellh.ghostty": .code, "com.github.githubclient": .code, "com.axosoft.gitkraken": .code,
        "com.fournova.tower3": .code, "com.docker.docker": .code, "com.postmanlabs.mac": .code,
        "com.tinyapp.tableplus": .code,

        // Design, illustration, photo
        "com.figma.desktop": .design, "com.bohemiancoding.sketch3": .design,
        "com.pixelmatorteam.pixelmator.x": .design, "com.pixelmatorteam.pixelmator.pro": .design,
        "com.lunarg.aseprite": .design, "com.aseprite.aseprite": .design, "com.apple.photos": .design,

        // Video
        "com.apple.finalcut": .video, "com.apple.imovieapp": .video, "com.apple.motionapp": .video,
        "com.blackmagic-design.davinciresolve": .video, "com.blackmagic-design.davinciresolvelite": .video,
        "com.lemon.lvoverseas": .video, // CapCut
        "com.obsproject.obs-studio": .video, "com.timpler.screenstudio": .video,

        // Music: making and listening
        "com.apple.logic10": .music, "com.apple.garageband10": .music, "com.apple.mainstage3": .music,
        "com.image-line.flstudio": .music, "com.spotify.client": .music, "com.apple.music": .music,

        // Worlds: 3D and game engines
        "org.blenderfoundation.blender": .worlds, "com.epicgames.unrealeditor": .worlds,
        "org.godotengine.godot": .worlds, "com.maxon.cinema4d": .worlds, "com.pixologic.zbrush": .worlds,

        // Study: notes, writing, reading
        "notion.id": .study, "md.obsidian": .study, "com.apple.notes": .study, "net.shinyfrog.bear": .study,
        "com.lukilabs.lukiapp": .study, // Craft
        "com.ulyssesapp.mac": .study, "com.literatureandlatte.scrivener3": .study, "pro.writer.mac": .study,
        "com.apple.ibooksx": .study, "com.amazon.lassen": .study, // Kindle
        "net.ankiweb.dtop": .study, "org.zotero.zotero": .study, "com.devon-technologies.think3": .study,
        "com.apple.preview": .study, "com.microsoft.onenote.mac": .study,

        // Plan: calendars and to-dos
        "com.apple.ical": .plan, "com.apple.reminders": .plan, "com.culturedcode.thingsmac": .plan,
        "com.todoist.mac.todoist": .plan, "com.flexibits.fantastical2.mac": .plan,
        "com.ticktick.task.mac": .plan, "com.linear": .plan,

        // Chat: personal messages
        "com.apple.mobilesms": .chat, "com.apple.facetime": .chat, "com.kakao.kakaotalkmac": .chat,
        "jp.naver.line.mac": .chat, "net.whatsapp.whatsapp": .chat, "ru.keepcoder.telegram": .chat,
        "org.telegram.desktop": .chat, "org.whispersystems.signal-desktop": .chat, "com.hnc.discord": .chat,
        "com.facebook.archon": .chat, // Messenger

        // Play: games and watching
        "com.valvesoftware.steam": .play, "com.epicgames.epicgameslauncher": .play,
        "com.mojang.minecraftlauncher": .play, "com.nvidia.gfnpc.mall": .play, // GeForce NOW
        "com.apple.tv": .play, "com.colliderli.iina": .play, "org.videolan.vlc": .play,
        "com.firecore.infuse": .play, "com.apple.podcasts": .play,

        // Browsers: neutral
        "com.apple.safari": .browser, "company.thebrowser.browser": .browser, "org.mozilla.firefox": .browser,
        "com.microsoft.edgemac": .browser, "com.brave.browser": .browser, "com.kagi.kagimacos": .browser,
        "app.zen-browser.zen": .browser, "com.operasoftware.opera": .browser, "com.vivaldi.vivaldi": .browser,
    ]

    /// Checked in order, so longer prefixes come first.
    public static let defaultKindPrefixes: [(prefix: String, kind: ActivityKind)] = [
        ("com.apple.dt.", .code),
        ("com.jetbrains.", .code),
        ("com.apple.iwork.", .work),
        ("com.adobe.premierepro", .video),
        ("com.adobe.aftereffects", .video),
        ("com.adobe.audition", .music),
        ("com.adobe.", .design),
        ("com.seriflabs.", .design),
        ("com.ableton.", .music),
        ("com.unity3d.", .worlds),
        ("com.sidefx.houdini", .worlds),
        ("com.autodesk.maya", .worlds),
        ("com.omnigroup.omnifocus", .plan),
        ("com.blizzard.", .play),
        ("com.riotgames.", .play),
        ("com.google.chrome", .browser),
    ]

    private let overrides: [String: ActivityCategory]
    private let kindOverrides: [String: ActivityKind]

    public init(overrides: [String: ActivityCategory] = [:], kindOverrides: [String: ActivityKind] = [:]) {
        var lowered: [String: ActivityCategory] = [:]
        for (key, value) in overrides { lowered[key.lowercased()] = value }
        self.overrides = lowered
        var loweredKinds: [String: ActivityKind] = [:]
        for (key, value) in kindOverrides { loweredKinds[key.lowercased()] = value }
        self.kindOverrides = loweredKinds
    }

    /// Lookup order: kind overrides → the user's category override (as its usual kind) →
    /// exact table → prefixes → the kind implied by the app's default category → `.other`.
    public func kind(forBundleID bundleID: String?) -> ActivityKind {
        guard let id = bundleID?.lowercased(), !id.isEmpty else { return .other }
        if let kind = kindOverrides[id] { return kind }
        if let category = overrides[id] { return ActivityKind.fallback(for: category) }
        if let kind = Self.defaultKinds[id] { return kind }
        for rule in Self.defaultKindPrefixes where id.hasPrefix(rule.prefix) {
            return rule.kind
        }
        return ActivityKind.fallback(for: category(forBundleID: id))
    }

    public func category(forBundleID bundleID: String?) -> ActivityCategory {
        guard let id = bundleID?.lowercased(), !id.isEmpty else { return .other }
        if let category = overrides[id] { return category }
        if let category = Self.defaultExact[id] { return category }
        for rule in Self.defaultPrefixes where id.hasPrefix(rule.prefix) {
            return rule.category
        }
        return .other
    }
}
