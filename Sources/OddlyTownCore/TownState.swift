import Foundation

/// Everything that grows, plus the user's decorations. Persisted as JSON; decoding is
/// lenient so older (v1) or partially damaged files load with defaults instead of failing.
///
/// Schema history: v1 (0.1.0) — growth and activity. v2 (0.2.0) — adds `decor`.
/// 0.4 adds the theme fields (`kindSeconds`, `levelKindSeconds`, `levelGrowthSeconds`,
/// `blocks`) without a version bump: missing fields decode as empty.
public struct TownState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var createdAt: Date
    /// Town time accumulated while the app ran (after the daily cap).
    public var growthSeconds: TimeInterval
    /// Estimated frontmost-app seconds per category (only while tracking is enabled).
    public var activitySeconds: [ActivityCategory: TimeInterval]
    /// Day key ("yyyy-MM-dd") that `growthSecondsOnCapDay` belongs to.
    public var capDay: String?
    public var growthSecondsOnCapDay: TimeInterval
    /// Town Mode decorations. v1 files get `DecorLayout.standard`.
    public var decor: DecorLayout
    /// Estimated frontmost-app seconds per kind, lifetime (only while tracking is enabled).
    public var kindSeconds: [ActivityKind: TimeInterval]
    /// Seconds per kind since the last level-up: decides the next block's theme.
    public var levelKindSeconds: [ActivityKind: TimeInterval]
    /// Town time credited since the last level-up.
    public var levelGrowthSeconds: TimeInterval
    /// Back-row block themes, one per level from `ThemePlanner.firstBlockLevel`, in level order.
    /// Once decided a block never changes.
    public var blocks: [TownTheme]
    /// The theme the player picked for the next blocks (Settings → Next buildings); nil =
    /// from app use (Countryside without activity tracking). Blocks already built stay.
    public var chosenTheme: TownTheme?
    /// Indexes into `blocks` that came from `chosenTheme`, not from app use, so erasing
    /// activity history keeps them.
    public var chosenBlocks: Set<Int>

    public init(
        createdAt: Date = Date(),
        growthSeconds: TimeInterval = 0,
        activitySeconds: [ActivityCategory: TimeInterval] = [:],
        capDay: String? = nil,
        growthSecondsOnCapDay: TimeInterval = 0,
        decor: DecorLayout = .standard,
        kindSeconds: [ActivityKind: TimeInterval] = [:],
        levelKindSeconds: [ActivityKind: TimeInterval] = [:],
        levelGrowthSeconds: TimeInterval = 0,
        blocks: [TownTheme] = [],
        chosenTheme: TownTheme? = nil,
        chosenBlocks: Set<Int> = []
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.createdAt = createdAt
        self.growthSeconds = growthSeconds
        self.activitySeconds = activitySeconds
        self.capDay = capDay
        self.growthSecondsOnCapDay = growthSecondsOnCapDay
        self.decor = decor
        self.kindSeconds = kindSeconds
        self.levelKindSeconds = levelKindSeconds
        self.levelGrowthSeconds = levelGrowthSeconds
        self.blocks = blocks
        self.chosenTheme = chosenTheme
        self.chosenBlocks = chosenBlocks
    }

    public func activitySeconds(for category: ActivityCategory) -> TimeInterval {
        activitySeconds[category] ?? 0
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, createdAt, growthSeconds, activitySeconds, capDay, growthSecondsOnCapDay, decor
        case kindSeconds, levelKindSeconds, levelGrowthSeconds, blocks, chosenTheme, chosenBlocks
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Older files are upgraded in memory and written back as the current version on next save.
        schemaVersion = Self.currentSchemaVersion
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        growthSeconds = Self.sanitize((try? c.decodeIfPresent(Double.self, forKey: .growthSeconds)) ?? 0)
        // Decode as [String: Double] so an unknown category key doesn't discard the rest.
        let raw = (try? c.decodeIfPresent([String: Double].self, forKey: .activitySeconds)) ?? [:]
        var activity: [ActivityCategory: TimeInterval] = [:]
        for (key, value) in raw {
            if let category = ActivityCategory(rawValue: key) { activity[category] = Self.sanitize(value) }
        }
        activitySeconds = activity
        capDay = try? c.decodeIfPresent(String.self, forKey: .capDay)
        growthSecondsOnCapDay = Self.sanitize((try? c.decodeIfPresent(Double.self, forKey: .growthSecondsOnCapDay)) ?? 0)
        decor = (try? c.decodeIfPresent(DecorLayout.self, forKey: .decor)) ?? .standard
        kindSeconds = Self.decodeKinds(c, .kindSeconds)
        levelKindSeconds = Self.decodeKinds(c, .levelKindSeconds)
        levelGrowthSeconds = Self.sanitize((try? c.decodeIfPresent(Double.self, forKey: .levelGrowthSeconds)) ?? 0)
        // Unknown theme names (a newer version's) become Countryside so block positions hold.
        let rawBlocks = (try? c.decodeIfPresent([String].self, forKey: .blocks)) ?? []
        blocks = rawBlocks.map { TownTheme(rawValue: $0) ?? .countryside }
        chosenTheme = (try? c.decodeIfPresent(String.self, forKey: .chosenTheme)).flatMap { $0 }
            .flatMap(TownTheme.init(rawValue:))
        let rawChosen = (try? c.decodeIfPresent([Int].self, forKey: .chosenBlocks)) ?? []
        chosenBlocks = Set(rawChosen.filter { rawBlocks.indices.contains($0) })
    }

    /// As `[String: Double]` so an unknown kind doesn't discard the rest.
    private static func decodeKinds(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> [ActivityKind: TimeInterval] {
        let raw = (try? c.decodeIfPresent([String: Double].self, forKey: key)) ?? [:]
        var kinds: [ActivityKind: TimeInterval] = [:]
        for (name, value) in raw {
            if let kind = ActivityKind(rawValue: name) { kinds[kind] = sanitize(value) }
        }
        return kinds
    }

    /// Activity history erased (Settings → Erase activity history): times go, and blocks
    /// keep their places but lose their themes, so the town can't hint at past app use.
    /// Blocks the player picked (`chosenBlocks`) keep theirs: they say nothing about app use.
    public func forgettingActivity() -> TownState {
        var next = self
        next.activitySeconds = [:]
        next.kindSeconds = [:]
        next.levelKindSeconds = [:]
        next.blocks = blocks.enumerated().map { chosenBlocks.contains($0.offset) ? $0.element : .countryside }
        return next
    }

    static func sanitize(_ value: Double) -> Double {
        value.isFinite && value > 0 ? value : 0
    }
}
