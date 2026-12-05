import Foundation

// Town themes: Levels 4…10 each build one back-row block in the theme that led while the
// town was at the level before. Design: docs/DESIGN-TOWN-THEMES.md.
//
// Privacy: like `ActivityCategory`, only these coarse buckets and their seconds are stored.

/// What kind of app was in front, a little finer than `ActivityCategory`. Picks the theme.
public enum ActivityKind: String, Codable, CaseIterable, CodingKeyRepresentable, Sendable {
    case work, code, design, video, music, worlds, study, plan, chat, play
    /// No theme: what a browser was used for isn't known.
    case browser
    /// No theme: everything not in the table.
    case other

    /// The theme this kind builds; nil for the neutral kinds.
    public var theme: TownTheme? {
        switch self {
        case .work: return .metropolis
        case .code: return .launchTown
        case .design: return .artistHill
        case .video: return .studioLot
        case .music: return .musicQuarter
        case .worlds: return .castleTown
        case .study: return .scholarTown
        case .plan: return .gardenTown
        case .chat: return .harbor
        case .play: return .boardwalk
        case .browser, .other: return nil
        }
    }

    /// The kind assumed for time that only has a category (older saves, category overrides).
    public static func fallback(for category: ActivityCategory) -> ActivityKind {
        switch category {
        case .development: return .code
        case .creative: return .design
        case .productivity: return .work
        case .entertainment: return .play
        case .other: return .other
        }
    }
}

public enum TownTheme: String, Codable, CaseIterable, Sendable {
    case metropolis, launchTown, artistHill, studioLot, musicQuarter, castleTown
    case scholarTown, gardenTown, harbor, boardwalk, countryside

    public var displayName: String {
        switch self {
        case .metropolis: return "Metropolis"
        case .launchTown: return "Launch Town"
        case .artistHill: return "Artist Hill"
        case .studioLot: return "Studio Lot"
        case .musicQuarter: return "Music Quarter"
        case .castleTown: return "Castle Town"
        case .scholarTown: return "Scholar Town"
        case .gardenTown: return "Garden Town"
        case .harbor: return "Harbor"
        case .boardwalk: return "Boardwalk"
        case .countryside: return "Countryside"
        }
    }

    /// Its backdrop is water, drawn first so other backdrops sit beyond it.
    public var hasSea: Bool { self == .harbor || self == .boardwalk }

    /// The theme's spot at the end of the side path, while it leads (`TownSnapshot.outing`):
    /// (the place, what a resident there is doing).
    public var outing: (place: String, doing: String) {
        switch self {
        case .metropolis: return ("a bus stop", "Waiting for the bus")
        case .launchTown: return ("a model rocket pad", "Checking the model rocket")
        case .artistHill: return ("a painted wall", "Looking at the mural")
        case .studioLot: return ("a little film set", "Watching a shoot")
        case .musicQuarter: return ("a street piano", "Playing the street piano")
        case .castleTown: return ("a quest board", "Reading the quest board")
        case .scholarTown: return ("a book stall", "Browsing the book stall")
        case .gardenTown: return ("an allotment", "Tending the allotment")
        case .harbor: return ("a little jetty", "At the jetty")
        case .boardwalk: return ("an ice-cream cart", "At the ice-cream cart")
        case .countryside: return ("a hen coop", "Feeding the hens")
        }
    }
}

/// One back-row block as it's drawn.
public struct PlacedBlock: Equatable, Sendable {
    /// Index into `ThemePlanner.lotCenters`.
    public var lot: Int
    public var theme: TownTheme
    /// 0 for the theme's first block, 1 for its second, …
    public var index: Int
    /// The theme's 5th block, moved to the centre lot.
    public var isLandmark: Bool { index == ThemePlanner.landmarkIndex }
    /// How many blocks the theme has in the whole town (some pieces grow with it).
    public var tier: Int

    public init(lot: Int, theme: TownTheme, index: Int, tier: Int) {
        self.lot = lot
        self.theme = theme
        self.index = index
        self.tier = tier
    }
}

/// Pure rules for choosing and placing blocks.
public enum ThemePlanner {
    /// The first level that builds a block.
    public static let firstBlockLevel = 4
    /// Back-row lot centres in art pixels, filled from the middle out.
    public static let lotCenters = [70, 48, 92, 27, 113, 8, 132]
    /// A theme's 5th block (index 4) is its landmark.
    public static let landmarkIndex = 4
    /// Below this share of the level's growth time spent in themed apps, the block is Countryside.
    public static let minimumThemedShare = 0.25
    /// A theme's backdrop shows once it has this many blocks.
    public static let backdropMinimum = 2

    /// The theme a level-up builds, from the time per kind during the level that just ended.
    /// `growth` is the town time credited during that level; `previous` breaks ties.
    public static func theme(window: [ActivityKind: TimeInterval], growth: TimeInterval,
                             previous: TownTheme?) -> TownTheme {
        lead(window: window, growth: growth, previous: previous)?.theme ?? .countryside
    }

    /// The leading theme and its share of themed time, or nil when the block would be Countryside.
    public static func lead(window: [ActivityKind: TimeInterval], growth: TimeInterval,
                            previous: TownTheme?) -> (theme: TownTheme, share: Double)? {
        var perTheme: [TownTheme: TimeInterval] = [:]
        for (kind, seconds) in window where seconds.isFinite && seconds > 0 {
            if let theme = kind.theme { perTheme[theme, default: 0] += seconds }
        }
        let themed = perTheme.values.reduce(0, +)
        guard themed > 0, themed >= max(0, growth) * minimumThemedShare else { return nil }
        let best = perTheme.values.max() ?? 0
        let tied = TownTheme.allCases.filter { perTheme[$0] == best }
        let winner = previous.flatMap { tied.contains($0) ? $0 : nil } ?? tied[0]
        return (winner, best / themed)
    }

    /// The side path's spot keeps this span (art pixels) clear of the back-row extras.
    public static let outingSpan = 44...63
    /// A boundary that would fall on the spot moves here, behind the well.
    public static let boundaryClear = 66

    /// Where two themes meet in the back row: the midpoints between neighbouring lots of
    /// different themes, left to right. A pair of cypresses stands at each, so a mixed town
    /// reads as one place rather than pasted-together pieces.
    public static func boundaries(_ placed: [PlacedBlock]) -> [Int] {
        let byX = placed.map { (x: lotCenters[$0.lot], theme: $0.theme) }.sorted { $0.x < $1.x }
        return zip(byX, byX.dropFirst()).compactMap { a, b in
            guard a.theme != b.theme else { return nil }
            let x = (a.x + b.x) / 2
            return outingSpan.contains(x) ? boundaryClear : x
        }
    }

    /// Where each block goes, in level order. A landmark takes the centre lot and the block
    /// that was there moves to the landmark's lot.
    public static func layout(_ blocks: [TownTheme]) -> [PlacedBlock] {
        let shown = Array(blocks.prefix(lotCenters.count))
        var seen: [TownTheme: Int] = [:]
        var placed: [PlacedBlock] = []
        for (i, theme) in shown.enumerated() {
            let index = seen[theme, default: 0]
            seen[theme] = index + 1
            placed.append(PlacedBlock(lot: i, theme: theme, index: index, tier: 0))
        }
        for i in placed.indices { placed[i].tier = seen[placed[i].theme] ?? 0 }
        if let landmark = placed.firstIndex(where: \.isLandmark), landmark != 0 {
            placed[0].lot = placed[landmark].lot
            placed[landmark].lot = 0
        }
        return placed
    }

    /// The lot the next block will take, or nil when all lots are built.
    public static func nextLot(after layout: [PlacedBlock]) -> Int? {
        let taken = Set(layout.map(\.lot))
        return lotCenters.indices.first { !taken.contains($0) }
    }

    /// Themes whose backdrop shows, in drawing order: water first, the leading theme last.
    public static func backdrops(_ blocks: [TownTheme]) -> [TownTheme] {
        let shown = Array(blocks.prefix(lotCenters.count))
        var counts: [TownTheme: Int] = [:]
        for theme in shown { counts[theme, default: 0] += 1 }
        guard let lead = leadingTheme(shown) else { return [] }
        var firstSeen: [TownTheme] = []
        for theme in shown where !firstSeen.contains(theme) { firstSeen.append(theme) }
        let eligible = firstSeen.filter { counts[$0, default: 0] >= backdropMinimum }
        return eligible.filter(\.hasSea) + eligible.filter { !$0.hasSea && $0 != lead }
            + (eligible.contains(lead) && !lead.hasSea ? [lead] : [])
    }

    /// The theme with the most blocks; ties go to the one built most recently.
    public static func leadingTheme(_ blocks: [TownTheme]) -> TownTheme? {
        var counts: [TownTheme: Int] = [:]
        for theme in blocks { counts[theme, default: 0] += 1 }
        let best = counts.values.max() ?? 0
        return blocks.last { counts[$0] == best }
    }
}

/// What the next back-row block will be, for Town Status: where, what, and how sure.
public struct BlockForecast: Equatable, Sendable {
    public var theme: TownTheme
    /// The leading theme's share of themed app time this level; nil when no theme leads (Countryside).
    public var share: Double?
    /// Index into `ThemePlanner.lotCenters` where it goes (a landmark takes the centre).
    public var lot: Int
    /// The block it would be, e.g. "warehouse".
    public var pieceName: String
    /// The building site is up (the level is half way).
    public var underConstruction: Bool
    /// The player picked the theme (`TownState.chosenTheme`), so it can't change with app use.
    public var chosen: Bool

    /// From this share of themed time on, a lead counts as settled once the site is up.
    public static let settledShare = 0.6

    /// The site is up and one theme clearly leads, so the name can be shown.
    public var isSettled: Bool { underConstruction && (chosen || (share ?? 0) >= Self.settledShare) }

    public init(theme: TownTheme, share: Double?, lot: Int, pieceName: String, underConstruction: Bool,
                chosen: Bool = false) {
        self.theme = theme
        self.share = share
        self.lot = lot
        self.pieceName = pieceName
        self.underConstruction = underConstruction
        self.chosen = chosen
    }

    /// Where the lot is, from the village's point of view.
    public var place: String { ThemePlanner.lotPlaces[min(max(lot, 0), ThemePlanner.lotPlaces.count - 1)] }

    /// One line for Town Status.
    public var text: String {
        let article = "aeiou".contains(pieceName.prefix(1).lowercased()) ? "an" : "a"
        if chosen {
            let what = "\(article) \(pieceName) (\(theme.displayName), your choice)"
            return underConstruction ? "Being built \(place): \(what)." : "Next building goes \(place): \(what)."
        }
        let percent = share.map { "\(Int(($0 * 100).rounded()))%" }
        if isSettled, let percent {
            return "Being built \(place): \(article) \(pieceName) (\(theme.displayName), \(percent) of themed app time)."
        }
        let lead = percent.map { "\(theme.displayName) leads with \($0)" } ?? "Countryside so far, no app type leads"
        if underConstruction {
            return "Building site \(place). \(lead), so it could still change."
        }
        return "Next building goes \(place). \(lead)."
    }
}

extension ThemePlanner {
    /// How Town Status names each lot (same order as `lotCenters`).
    public static let lotPlaces = [
        "in the middle, behind the well", "left of the middle", "behind the blue house", "behind the cottage",
        "behind the workshop", "at the far left", "at the far right",
    ]

    /// Block names per theme, by the theme's block index (index 4 is the landmark).
    public static let pieceNames: [TownTheme: [String]] = [
        .metropolis: ["brick office", "stone tower", "glass tower", "brick block", "art-deco tower", "steel tower",
                      "glass office"],
        .launchTown: ["lab", "hangar", "control tower", "pair of fuel tanks", "rocket pad", "assembly hall", "tall lab"],
        .artistHill: ["row of painted houses", "gallery", "row of painted houses", "row of painted houses",
                      "giant paintbrush", "row of painted houses", "row of painted houses"],
        .studioLot: ["film stage", "studio office", "second film stage", "third film stage", "premiere theatre",
                     "prop shop", "water tower"],
        .musicQuarter: ["club", "speaker stack", "second club", "radio tower", "band shell", "third club",
                        "record shop"],
        .castleTown: ["stone tower", "gate tower", "tall tower", "guild house", "castle keep", "green-roofed tower",
                      "watchtower"],
        .scholarTown: ["brick hall", "library", "great hall", "observatory", "clock tower", "lecture hall",
                       "dormitory"],
        .gardenTown: ["greenhouse", "topiary garden", "gazebo", "big greenhouse", "glass dome", "topiary garden",
                      "small greenhouse"],
        .harbor: ["warehouse", "crane", "stack of containers", "red warehouse", "lighthouse", "second crane",
                  "teal warehouse"],
        .boardwalk: ["striped tent", "carousel", "drop tower", "roller coaster", "Ferris wheel", "arcade",
                     "second carousel"],
        .countryside: ["barn", "farmhouse", "silo", "orchard", "windmill", "tall silo", "second orchard"],
    ]

    /// Where the next block of `theme` goes after `blocks`, and what it is. Nil when every lot is built.
    public static func next(_ theme: TownTheme, after blocks: [TownTheme]) -> (lot: Int, pieceName: String)? {
        guard let free = nextLot(after: layout(blocks)) else { return nil }
        let index = blocks.prefix(lotCenters.count).filter { $0 == theme }.count
        let names = pieceNames[theme] ?? []
        let name = names.isEmpty ? "building" : names[min(index, names.count - 1)]
        // A landmark takes the centre lot (the block there moves to the free one).
        return (index == landmarkIndex ? 0 : free, name)
    }
}
