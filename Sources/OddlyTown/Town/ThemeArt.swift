import SpriteKit
import OddlyTownCore

// Back-row art for the town themes (docs/DESIGN-TOWN-THEMES.md), drawn in code.
// A line-by-line port of scripts/render-theme-preview.py: change one, change the other.
//
// Each piece is drawn on a 140 × 60 canvas in art pixels (y up, like the scene), cropped to
// what it covers and turned into ASCII rows + palette, so it gets the same texture cache,
// PNG overrides and winter snow as the rest of the art ('k' = outline, 'y' = window glass).
// Night lights are a second, untinted texture.

/// One back-row sprite: a cropped body and, optionally, its night lights.
struct ThemeSprite {
    let name: String
    let rows: [String]
    let palette: [Character: UInt32]
    let left: Int
    let bottom: Int
    /// Winter snow on top (structures and hills, not water).
    let snows: Bool
    let lights: (texture: SKTexture, left: Int, bottom: Int)?
}

struct PixelCanvas {
    static let width = 140, height = 60
    static let base = 15
    static let outline: UInt32 = 0x3B2A33
    static let glass: UInt32 = 0x9CCBE8
    static let lit: UInt32 = 0xFFD36E

    private(set) var body = [UInt32?](repeating: nil, count: width * height)
    private(set) var glow = [UInt32?](repeating: nil, count: width * height)

    // MARK: Primitives (art pixels, y up)

    mutating func px(_ x: Int, _ y: Int, _ c: UInt32) {
        guard (0..<Self.width).contains(x), (0..<Self.height).contains(y) else { return }
        body[y * Self.width + x] = c
    }
    mutating func light(_ x: Int, _ y: Int, _ c: UInt32 = PixelCanvas.lit) {
        guard (0..<Self.width).contains(x), (0..<Self.height).contains(y) else { return }
        glow[y * Self.width + x] = c
    }
    mutating func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        guard w > 0, h > 0 else { return }
        for yy in y..<(y + h) { for xx in x..<(x + w) { px(xx, yy, c) } }
    }
    mutating func hline(_ x0: Int, _ x1: Int, _ y: Int, _ c: UInt32) {
        guard x1 >= x0 else { return }
        for x in x0...x1 { px(x, y, c) }
    }
    mutating func vline(_ x: Int, _ y0: Int, _ y1: Int, _ c: UInt32) {
        guard y1 >= y0 else { return }
        for y in y0...y1 { px(x, y, c) }
    }
    mutating func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: UInt32) {
        let n = max(1, max(abs(x1 - x0), abs(y1 - y0)))
        for i in 0...n {
            let t = Double(i) / Double(n)
            px(Int((Double(x0) + Double(x1 - x0) * t).rounded()), Int((Double(y0) + Double(y1 - y0) * t).rounded()), c)
        }
    }

    /// Outlined box from `base` up to base+h; right column shaded; returns the top y.
    @discardableResult
    mutating func block(_ x: Int, _ w: Int, _ h: Int, _ bodyColor: UInt32, _ shade: UInt32? = nil,
                        base: Int = PixelCanvas.base, roof: UInt32? = nil) -> Int {
        fill(x, base, w, h, Self.outline)
        fill(x + 1, base, w - 2, h - 1, bodyColor)
        if let shade { fill(x + w - 2, base, 1, h - 1, shade) }
        if let roof { hline(x + 1, x + w - 2, base + h - 2, roof) }
        return base + h
    }

    mutating func windows(_ x: Int, _ w: Int, _ y0: Int, _ y1: Int, c: UInt32 = PixelCanvas.glass,
                          dx: Int = 2, dy: Int = 3, lit: Double = 0.6, seed: Int = 0) {
        for (j, y) in stride(from: y0, to: y1, by: dy).enumerated() {
            for (i, xx) in stride(from: x, to: x + w, by: dx).enumerated() {
                px(xx, y, c)
                if Double(Self.hash(seed * 977 + j * 31 + i * 7 + xx)) < 255 * lit { light(xx, y) }
            }
        }
    }

    /// Pitched roof over a box of width w whose top is y.
    mutating func gable(_ x: Int, _ w: Int, _ y: Int, _ c: UInt32, _ dark: UInt32) {
        let half = (w + 1) / 2
        for i in 0...half {
            hline(x + i, x + w - 1 - i, y + i, Self.outline)
            if i < half { hline(x + i + 1, x + w - 2 - i, y + i, i % 2 == 0 ? c : dark) }
        }
    }

    mutating func disc(_ cx: Int, _ cy: Int, _ r: Int, _ c: UInt32, ring: UInt32? = nil, topOnly: Bool = false) {
        guard r >= 0 else { return }
        let rr = Double(r)
        for y in -r...r {
            if topOnly && y < 0 { continue }
            for x in -r...r {
                let d = Double(x * x + y * y)
                guard d <= rr * rr + rr * 0.6 else { continue }
                let edge = d > (rr - 1) * (rr - 1) + (rr - 1) * 0.6
                px(cx + x, cy + y, ring != nil && edge ? ring! : c)
            }
        }
    }

    private static let font: [Character: [String]] = [
        "O": ["###", "#.#", "#.#", "#.#", "###"], "D": ["##.", "#.#", "#.#", "#.#", "##."],
        "L": ["#..", "#..", "#..", "#..", "###"], "Y": ["#.#", "#.#", ".#.", ".#.", ".#."],
        "1": [".#.", "##.", ".#.", ".#.", "###"], "2": ["##.", "..#", ".#.", "#..", "###"],
        "3": ["##.", "..#", ".#.", "..#", "##."],
    ]
    mutating func text(_ s: String, _ x: Int, _ top: Int, _ c: UInt32, step: Int = 4) {
        var x = x
        for ch in s {
            for (r, row) in (Self.font[ch] ?? []).enumerated() {
                for (i, b) in row.enumerated() where b == "#" { px(x + i, top - r, c) }
            }
            x += step
        }
    }

    /// ASCII rows (top row first); 'k' is always the outline.
    mutating func sprite(_ rows: [String], _ left: Int, _ base: Int, _ palette: [Character: UInt32]) {
        var p = palette
        p["k"] = Self.outline
        for (ry, row) in rows.enumerated() {
            for (rx, ch) in row.enumerated() {
                if let c = p[ch] { px(left + rx, base + rows.count - 1 - ry, c) }
            }
        }
    }

    mutating func hills(_ layers: [(amp: Double, mid: Double, freq: Double, phase: Double, c: UInt32)]) {
        for l in layers {
            for x in 0..<Self.width { vline(x, Self.base, Int(l.mid + l.amp * sin(Double(x) * l.freq + l.phase)), l.c) }
        }
    }

    static func hash(_ i: Int) -> Int { ((i &* 2_654_435_761) >> 9) & 0xFF }

    /// Fades everything drawn (not the night lights) toward `color` by `amount` (0–1), so
    /// ordinary back-row blocks sit behind the village and the landmark.
    mutating func haze(toward color: UInt32, amount: Double) {
        func channel(_ c: UInt32, _ shift: UInt32) -> Double { Double((c >> shift) & 0xFF) }
        for i in body.indices {
            guard let c = body[i] else { continue }
            var out: UInt32 = 0
            for shift: UInt32 in [16, 8, 0] {
                let v = channel(c, shift) * (1 - amount) + channel(color, shift) * amount
                out |= UInt32(v) << shift
            }
            body[i] = out
        }
    }

    // MARK: Output

    /// The drawn part as a sprite, or nil if nothing was drawn.
    func sprite(named name: String, snows: Bool) -> ThemeSprite? {
        guard let box = Self.bounds(body) else { return nil }
        var palette: [Character: UInt32] = [:]
        var chars: [UInt32: Character] = [Self.outline: "k", Self.glass: "y"]
        var pool = Array("abcdefghijlmnopqrstuvwxzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%&+-/:;<=>?@^_~")
        var rows: [String] = []
        for y in stride(from: box.maxY, through: box.minY, by: -1) {
            var row = ""
            for x in box.minX...box.maxX {
                guard let c = body[y * Self.width + x] else { row.append("."); continue }
                if chars[c] == nil { chars[c] = pool.isEmpty ? "z" : pool.removeFirst() }
                let ch = chars[c]!
                palette[ch] = c
                row.append(ch)
            }
            rows.append(row)
        }
        var lights: (texture: SKTexture, left: Int, bottom: Int)?
        if let lb = Self.bounds(glow) {
            let w = lb.maxX - lb.minX + 1, h = lb.maxY - lb.minY + 1
            let texture = PixelArt.make(width: w, height: h) { x, y -> (UInt32, Double)? in
                guard let c = glow[(lb.maxY - y) * Self.width + lb.minX + x] else { return nil }
                return (c, 1.0)
            }
            lights = (texture: texture, left: lb.minX, bottom: lb.minY)
        }
        return ThemeSprite(name: name, rows: rows, palette: palette, left: box.minX, bottom: box.minY,
                           snows: snows, lights: lights)
    }

    private static func bounds(_ grid: [UInt32?]) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where grid[y * width + x] != nil {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        return maxX < 0 ? nil : (minX, minY, maxX, maxY)
    }
}

// MARK: - Themes

/// Colours shared by the pieces.
private enum C {
    static let k = PixelCanvas.outline, glass = PixelCanvas.glass, lit = PixelCanvas.lit
    static let brick: UInt32 = 0xB5654A, brickD: UInt32 = 0x8E4A37
    static let stone: UInt32 = 0xD9CBB0, stoneD: UInt32 = 0xB3A385
    static let steel: UInt32 = 0x8FA3BD, steelD: UInt32 = 0x6C7F99
    static let teal: UInt32 = 0x6FA3A6, tealD: UInt32 = 0x4F7F84
    static let darkG: UInt32 = 0x5D6E86, darkGD: UInt32 = 0x47566B
    static let red: UInt32 = 0xD0644A, redD: UInt32 = 0x9C3D2E
    static let cream: UInt32 = 0xF3E6C8, creamD: UInt32 = 0xDCC7A2
    static let white: UInt32 = 0xEDE7DA, whiteD: UInt32 = 0xD3CABA
    static let pastel: [(UInt32, UInt32)] = [(0xF29AB5, 0xD7779A), (0xA8DCC8, 0x84BFA9), (0xF6E08A, 0xD9C266),
                                             (0xC3A6E0, 0xA286C2), (0xF6B98A, 0xD99A6A)]
}

private let B = PixelCanvas.base

/// Ordinary blocks fade toward the far skyline's colour; the landmark keeps full contrast.
private let blockHaze = (color: UInt32(0xB9C6D6), amount: 0.30)
/// Sky is left above these (art pixels): ordinary blocks, and lower behind the two houses.
private let ordinaryTop = 44, lowTop = 34
/// Lot centres behind the cottage and the blue house: kept low so sky shows behind them.
private let lowLots: Set<Int> = [27, 92]

enum ThemeArt {
    private static var cache: [String: ThemeSprite?] = [:]

    private static func cached(_ name: String, snows: Bool = true, _ draw: (inout PixelCanvas) -> Void) -> ThemeSprite? {
        if let hit = cache[name] { return hit }
        var canvas = PixelCanvas()
        draw(&canvas)
        let made = canvas.sprite(named: name, snows: snows)
        cache[name] = made
        return made
    }

    /// One block as placed by `ThemePlanner.layout`.
    static func block(_ block: PlacedBlock) -> ThemeSprite? {
        let cx = ThemePlanner.lotCenters[block.lot]
        let k = block.index
        // Ordinary pieces 0–3, the landmark at index 4, pieces 4–5 after it.
        let piece = k == ThemePlanner.landmarkIndex ? -1 : (k < ThemePlanner.landmarkIndex ? k : k - 1)
        let tier = block.tier
        // Only Metropolis pieces change with the tier.
        let tierKey = block.theme == .metropolis ? "-t\(tier)" : ""
        return cached("theme-\(block.theme.rawValue)-\(piece < 0 ? "landmark" : "\(piece)")\(tierKey)-x\(cx)") { c in
            if piece < 0 {
                landmark(block.theme, &c, cx, tier)
            } else {
                ordinary(block.theme, piece % 6, &c, cx, tier)
                c.haze(toward: blockHaze.color, amount: blockHaze.amount)
            }
        }
    }

    /// A theme's backdrop. `horizon` is raised by water so later backdrops sit beyond it.
    static func backdrop(_ theme: TownTheme, tier: Int, horizon: inout Int) -> ThemeSprite? {
        let h = horizon
        if theme.hasSea { horizon = theme == .boardwalk ? 25 : 26 }
        let key = theme == .metropolis ? "-t\(tier)-h\(h)" : (theme == .harbor ? "-t\(min(tier, 3))" : "")
        return cached("theme-backdrop-\(theme.rawValue)\(key)", snows: !theme.hasSea) { c in
            drawBackdrop(theme, &c, tier, h)
        }
    }

    /// Scaffolding where the next block will go.
    static func construction(lot: Int) -> ThemeSprite? {
        let cx = ThemePlanner.lotCenters[lot]
        return cached("theme-construction-x\(cx)") { c in
            let wood: UInt32 = 0xB57D4C, pole: UInt32 = 0x8A5A34
            for x in stride(from: cx - 8, through: cx + 8, by: 8) { c.vline(x, B, B + 16, pole) }
            for y in stride(from: B + 5, through: B + 16, by: 5) { c.hline(cx - 9, cx + 9, y, wood) }
            c.line(cx - 8, B + 5, cx, B + 10, pole); c.line(cx, B + 10, cx + 8, B + 15, pole)
            c.fill(cx - 7, B, 14, 4, 0xA4A9AE); c.hline(cx - 7, cx + 6, B + 4, C.k)
            // Crane.
            c.vline(cx + 11, B, B + 24, 0xF2A541); c.hline(cx - 4, cx + 14, B + 24, 0xF2A541)
            c.vline(cx - 2, B + 19, B + 23, C.k); c.fill(cx - 3, B + 17, 3, 2, 0x5B8FD0)
            c.light(cx + 14, B + 25, 0xE0574A)
        }
    }

    /// The leading theme's spot behind the village (`TownSnapshot.outing`), at the end of a side
    /// path off the main path (`outingPathX`): the harbor jetty, a bus stop, a hen coop, …
    /// The main piece sits between the tree and the path; a small extra stands right of the
    /// path, clear of the well. Mirrors `OUTINGS` in render-theme-preview.py.
    /// `besideGarden` (`TownSnapshot.spotBesideGarden`): the art garden's easel takes the left
    /// of the gap, so the main piece moves `gardenShift` right and the extra is left out.
    static func outing(_ theme: TownTheme, besideGarden: Bool = false) -> ThemeSprite? {
        let shifted = besideGarden && TownSnapshot.spotMovesForGarden(theme)
        guard let art = outingArt(theme, extras: !shifted) else { return nil }
        guard shifted else { return art }
        return ThemeSprite(name: art.name, rows: art.rows, palette: art.palette, left: art.left + gardenShift,
                           bottom: art.bottom, snows: art.snows, lights: art.lights)
    }
    /// How far the main piece moves right when the easel stands beside it.
    static let gardenShift = 6
    /// The easel's left edge: normally, and when it shares the gap with a theme spot.
    static let easelLeft: CGFloat = 49
    static let easelLeftBesideSpot: CGFloat = 44

    private static func outingArt(_ theme: TownTheme, extras: Bool) -> ThemeSprite? {
        cached("theme-outing-\(theme.rawValue)\(extras ? "" : "-main")", snows: theme != .harbor) { c in
            switch theme {
            case .harbor:
                // Water inlet, rowboat and a short jetty.
                let plank: UInt32 = 0xB57D4C, plankD: UInt32 = 0x8A5A34, water: UInt32 = 0x5DA9D6
                for y in 16..<21 { c.hline(44, 63, y, water) }
                c.hline(44, 63, 20, 0x8CC8E8); c.hline(47, 49, 18, 0xBFE3F5); c.hline(60, 62, 19, 0xBFE3F5)
                c.fill(54, 17, 9, 2, plank); c.hline(54, 62, 19, plankD)
                for x in [54, 58, 62] { c.vline(x, 15, 16, plankD) }
                c.vline(62, 19, 22, C.k); c.px(62, 22, plankD)
                c.hline(45, 51, 18, C.k); c.hline(46, 50, 17, 0xD0644A); c.hline(47, 49, 16, C.k)
                // A lantern post at the jetty's end and a gull, so the low jetty shows.
                c.vline(63, 17, 26, C.k); c.fill(62, 26, 3, 2, 0xF6D55C); c.px(63, 28, C.k)
                for (i, x) in (48...52).enumerated() { c.px(x, 27 + i % 2, C.k) }
            case .artistHill:
                c.fill(45, 15, 17, 7, 0xF3E6C8); c.hline(44, 62, 22, C.k); c.vline(44, 15, 21, C.k)
                c.vline(62, 15, 21, C.k); c.fill(46, 17, 4, 3, 0xF29AB5); c.fill(51, 18, 3, 3, 0xF6D55C)
                c.fill(55, 16, 3, 3, 0x5B8FD0); c.fill(59, 18, 2, 2, 0x63A84C); c.line(45, 16, 49, 20, 0x9B6BD3)
                c.line(56, 20, 61, 16, 0xD0644A)
            case .boardwalk:
                c.fill(46, 16, 9, 5, 0xEDE7DA); c.hline(46, 54, 19, 0xF29AB5); c.hline(46, 54, 21, C.k)
                c.fill(47, 15, 2, 2, C.k); c.fill(52, 15, 2, 2, C.k); c.vline(50, 22, 27, C.k)
                c.px(47, 22, 0xF2A541); c.px(47, 23, 0xF29AB5); c.px(48, 22, 0xF2A541); c.px(48, 23, 0xF6D55C)
                c.hline(45, 55, 27, 0xF29AB5); c.hline(46, 54, 28, 0xF3E6C8); c.hline(47, 53, 29, 0xF29AB5)
                c.hline(48, 52, 30, C.k)
            case .castleTown:
                c.vline(47, 15, 24, 0x8A5A34); c.vline(54, 15, 24, 0x8A5A34); c.fill(47, 19, 8, 6, 0xB57D4C)
                c.hline(46, 55, 25, C.k); c.hline(47, 54, 26, 0x9C3D2E); c.fill(48, 21, 2, 3, 0xF3E6C8)
                c.fill(51, 20, 2, 3, 0xF3E6C8); c.px(49, 23, 0xD0644A); c.px(52, 22, 0xD0644A)
                if extras {
                    c.vline(58, 15, 27, C.k); c.fill(59, 23, 3, 3, 0x5B7FC4); c.px(62, 24, 0x5B7FC4)
                }
            case .countryside:
                c.vline(48, 15, 15, C.k); c.vline(53, 15, 15, C.k); c.fill(47, 16, 8, 5, 0xD0644A)
                c.vline(46, 16, 20, C.k); c.vline(55, 16, 20, C.k); c.fill(50, 16, 2, 3, C.k)
                c.hline(46, 55, 21, 0x8A5A34); c.hline(47, 54, 22, 0x8A5A34); c.hline(48, 53, 23, 0x8A5A34)
                c.hline(49, 52, 24, C.k)
                if extras {
                    c.fill(59, 16, 3, 2, 0xEDE7DA); c.px(58, 17, 0xEDE7DA); c.px(58, 18, 0xD0644A)
                    c.px(57, 17, 0xF2A541); c.px(60, 15, 0xF2A541)
                }
            case .gardenTown:
                c.fill(45, 15, 12, 3, 0x8A5A34); c.fill(46, 16, 10, 2, 0x6B4A3A); c.px(47, 18, 0x63A84C)
                c.px(47, 19, 0x8FC85A); c.px(46, 19, 0x63A84C); c.px(50, 18, 0x63A84C); c.px(50, 19, 0x8FC85A)
                c.px(49, 19, 0x63A84C); c.px(53, 18, 0x63A84C); c.px(53, 19, 0x8FC85A); c.px(52, 19, 0x63A84C)
                c.vline(56, 18, 21, 0x8A5A34); c.px(56, 21, 0xF3E6C8); c.vline(47, 18, 26, 0x8A5A34)
                c.vline(54, 18, 26, 0x8A5A34); c.hline(46, 55, 27, 0x8A5A34); c.px(47, 20, 0x63A84C)
                c.px(47, 23, 0x63A84C); c.px(54, 21, 0x63A84C); c.px(54, 24, 0x63A84C); c.px(48, 27, 0x63A84C)
                c.px(51, 27, 0x8FC85A); c.px(53, 27, 0x63A84C); c.px(46, 22, 0xD0644A); c.px(55, 23, 0xD0644A)
                c.px(50, 26, 0xD0644A)
                if extras {
                    c.fill(59, 15, 3, 3, 0x5B8FD0); c.hline(59, 61, 18, C.k); c.px(58, 17, 0x5B8FD0)
                    c.px(62, 17, 0x6C7F99)
                }
            case .launchTown:
                c.fill(46, 15, 10, 2, 0xA4A9AE); c.hline(46, 55, 17, C.k); c.vline(53, 18, 27, 0x6C7F99)
                c.fill(50, 19, 2, 7, 0xEDE7DA); c.vline(49, 20, 25, C.k); c.px(50, 26, 0xD0644A)
                c.px(51, 26, 0xD0644A); c.px(50, 27, C.k); c.px(49, 19, 0xD0644A); c.px(52, 19, 0xD0644A)
                c.hline(50, 51, 22, 0xD0644A)
                if extras {
                    c.fill(58, 15, 3, 4, 0x8FA3BD); c.hline(58, 60, 19, C.k); c.px(59, 17, 0xE0574A)
                }
            case .metropolis:
                c.fill(47, 17, 8, 6, 0x9CCBE8); c.vline(46, 15, 24, C.k); c.vline(55, 15, 24, C.k)
                c.hline(45, 56, 25, C.k); c.hline(46, 55, 24, 0x8FA3BD); c.hline(47, 54, 17, 0xB57D4C)
                c.px(48, 16, C.k); c.px(53, 16, C.k); c.fill(52, 18, 2, 4, 0xF6D55C)
                if extras {
                    c.vline(59, 15, 22, 0x6C7F99); c.fill(58, 23, 3, 3, 0x5B8FD0); c.px(59, 24, 0xEDE7DA)
                }
            case .musicQuarter:
                c.fill(46, 15, 9, 8, 0x6B4A3A); c.vline(45, 15, 23, C.k); c.vline(55, 15, 23, C.k)
                c.hline(45, 55, 23, C.k); c.hline(46, 54, 24, 0x8A5A34); c.hline(46, 54, 19, 0xEDE7DA)
                c.px(47, 19, C.k); c.px(49, 19, C.k); c.px(52, 19, C.k); c.fill(48, 21, 5, 1, 0xF3E6C8)
                c.vline(51, 26, 28, C.k); c.px(50, 26, C.k); c.px(52, 28, C.k)
                if extras {
                    c.fill(58, 15, 5, 1, C.k); c.fill(59, 16, 3, 1, C.k); c.px(60, 17, 0xD0644A)
                }
            case .scholarTown:
                c.fill(45, 18, 11, 1, 0x8A5A34); c.vline(46, 15, 17, 0x8A5A34); c.vline(54, 15, 17, 0x8A5A34)
                c.fill(46, 19, 2, 3, 0xD0644A); c.fill(48, 19, 1, 4, 0x5B8FD0); c.fill(49, 19, 2, 3, 0x63A84C)
                c.fill(52, 19, 3, 2, 0xF6D55C); c.fill(52, 21, 3, 1, 0x9B6BD3); c.vline(45, 19, 25, 0x8A5A34)
                c.vline(55, 19, 25, 0x8A5A34); c.hline(44, 56, 26, C.k); c.px(44, 25, 0xD0644A)
                c.px(45, 25, 0xD0644A); c.px(46, 25, 0xF3E6C8); c.px(47, 25, 0xF3E6C8); c.px(48, 25, 0xD0644A)
                c.px(49, 25, 0xD0644A); c.px(50, 25, 0xF3E6C8); c.px(51, 25, 0xF3E6C8); c.px(52, 25, 0xD0644A)
                c.px(53, 25, 0xD0644A); c.px(54, 25, 0xF3E6C8); c.px(55, 25, 0xF3E6C8); c.px(56, 25, 0xD0644A)
                if extras {
                    c.line(58, 15, 60, 20, 0x8A5A34); c.line(62, 15, 60, 20, 0x8A5A34)
                    c.fill(59, 17, 3, 2, 0xF3E6C8)
                }
            case .studioLot:
                c.line(47, 15, 49, 20, C.k); c.line(51, 15, 49, 20, C.k); c.vline(49, 15, 20, C.k)
                c.fill(47, 21, 6, 4, 0x2E2A30); c.fill(45, 22, 2, 2, 0x6C7F99); c.fill(47, 25, 2, 2, C.k)
                c.fill(50, 25, 2, 2, C.k)
                if extras {
                    c.line(58, 15, 62, 19, 0x8A5A34); c.line(62, 15, 58, 19, 0x8A5A34)
                    c.hline(58, 62, 19, 0xD0644A); c.vline(58, 19, 23, 0x8A5A34); c.vline(62, 19, 23, 0x8A5A34)
                    c.fill(59, 21, 3, 2, 0xD0644A)
                }
            }
        }
    }
    /// Two slim cypresses where two themes meet (`ThemePlanner.boundaries`). Evergreen, so no
    /// seasonal colours; not hazed. Mirrors `boundary` in render-theme-preview.py.
    static func boundary(x: Int) -> ThemeSprite? {
        cached("theme-boundary-x\(x)") { c in
            cypress(&c, x - 2, 14)
            cypress(&c, x + 3, 10)
        }
    }

    private static func cypress(_ c: inout PixelCanvas, _ cx: Int, _ h: Int) {
        let leaf: UInt32 = 0x6F9A6A, leafD: UInt32 = 0x587F57
        c.vline(cx, B, B + 1, 0x6B4A3A)
        for i in 0..<h {
            let y = B + 2 + i
            if i == h - 1 { c.px(cx, y, C.k); continue }
            let r = i >= h - 2 ? 0 : (i >= h * 2 / 3 || i == 0 ? 1 : 2)
            c.px(cx - r - 1, y, C.k); c.px(cx + r + 1, y, C.k)
            c.hline(cx - r, cx, y, leaf); c.hline(cx + 1, cx + r, y, leafD)
        }
    }

    /// Left edge of the 2-pixel side path to the theme spot; residents stand at its top.
    static let outingPathX = 56

    // MARK: Dispatch

    private static func ordinary(_ theme: TownTheme, _ i: Int, _ c: inout PixelCanvas, _ cx: Int, _ t: Int) {
        switch theme {
        case .metropolis: cityTower(i, &c, cx, t)
        case .launchTown:
            switch i {
            case 0: lab(&c, cx)
            case 1: hangar(&c, cx)
            case 2: controlTower(&c, cx)
            case 3: fuelTanks(&c, cx)
            case 4: lab(&c, cx, w: 18, h: 12, body: 0xE4E0D6, shade: 0xC4BFB2, dish: false)
            default: lab(&c, cx, w: 12, h: 20)
            }
        case .artistHill:
            if i == 1 { museum(&c, cx) } else { rowPair([0, 0, 2, 3, 4, 1][i], &c, cx) }
        case .studioLot:
            switch i {
            case 0: stage("1", &c, cx)
            case 1: studioOffice(&c, cx)
            case 2: stage("2", &c, cx)
            case 3: stage("3", &c, cx)
            case 4:
                c.block(cx - 6, 12, 16, 0xC2826A, 0xA0664F)
                c.windows(cx - 4, 8, B + 3, B + 13, seed: 5)
            default: waterTower(&c, cx, B + 16, legs: 16)
            }
        case .musicQuarter:
            switch i {
            case 0: club(0, &c, cx)
            case 1: speakers(&c, cx)
            case 2: club(1, &c, cx)
            case 3: radioTower(&c, cx)
            case 4: club(2, &c, cx)
            default: recordShop(&c, cx)
            }
        case .castleTown:
            wall(&c, cx - 11, cx + 11)
            switch i {
            case 0: castleTower(&c, cx, 20)
            case 1: castleTower(&c, cx - 5, 16, roof: C.red, dark: C.redD, flag: 0x5B8FD0)
            case 2: castleTower(&c, cx, 24)
            case 3: rowHouse(3, &c, cx, 16)
            case 4: castleTower(&c, cx + 3, 18, roof: 0x63A84C, dark: 0x3F7A3A)
            default: castleTower(&c, cx, 21)
            }
        case .scholarTown:
            switch i {
            case 0: hall(&c, cx)
            case 1: library(&c, cx)
            case 2: hall(&c, cx, w: 18, h: 18)
            case 3: observatory(&c, cx)
            case 4: hall(&c, cx, w: 20, h: 14)
            default:
                c.block(cx - 5, 10, 24, C.brick, C.brickD)
                c.windows(cx - 3, 6, B + 3, B + 22, dx: 3, seed: 6)
            }
        case .gardenTown:
            switch i {
            case 0: greenhouse(&c, cx)
            case 1, 4: topiaries(&c, cx)
            case 2: gazebo(&c, cx)
            case 3: greenhouse(&c, cx, w: 20, h: 12)
            default: greenhouse(&c, cx, w: 14, h: 11)
            }
        case .harbor:
            switch i {
            case 0: warehouse(&c, cx)
            case 1, 4: crane(&c, cx)
            case 2: containers(&c, cx)
            case 3: warehouse(&c, cx, 0xC2826A, 0xA0664F)
            default: warehouse(&c, cx, C.teal, C.tealD)
            }
        case .boardwalk:
            switch i {
            case 0: bigTop(&c, cx)
            case 1, 5: carousel(&c, cx)
            case 2: dropTower(&c, cx)
            case 3: coaster(&c, cx)
            default: arcade(&c, cx)
            }
        case .countryside:
            switch i {
            case 0: barn(&c, cx)
            case 1: farmhouse(&c, cx)
            case 2: silo(&c, cx)
            case 3, 5: orchard(&c, cx)
            default: silo(&c, cx, h: 19)
            }
        }
    }

    private static func landmark(_ theme: TownTheme, _ c: inout PixelCanvas, _ cx: Int, _ t: Int) {
        switch theme {
        case .metropolis: decoTower(&c, cx, t)
        case .launchTown: launchPad(&c, cx)
        case .artistHill: bigBrush(&c, cx)
        case .studioLot: palace(&c, cx)
        case .musicQuarter: bandShell(&c, cx)
        case .castleTown: keep(&c, cx)
        case .scholarTown: clockTower(&c, cx)
        case .gardenTown: conservatory(&c, cx)
        case .harbor: lighthouse(&c, cx)
        case .boardwalk: ferris(&c, cx)
        case .countryside: windmill(&c, cx)
        }
    }

    private static func drawBackdrop(_ theme: TownTheme, _ c: inout PixelCanvas, _ tier: Int, _ horizon: Int) {
        switch theme {
        case .metropolis: hazeSkyline(&c, tier, horizon: horizon)
        case .launchTown: c.hills([(3, 21, 0.05, 1.0, 0xCDBE9A)])
        case .artistHill:
            c.hills([(5, 25, 0.045, 2.0, 0x9CCB7A)])
            for x in stride(from: 0, to: PixelCanvas.width, by: 9) { c.fill(x, B, 9, 6, C.pastel[(x / 9) % 5].0) }
            c.hline(0, PixelCanvas.width - 1, B + 6, C.k)
        case .studioLot:
            c.hills([(9, 38, 0.025, 1.2, 0xB9A77A), (3, 27, 0.06, 2.4, 0xA0B46B)])
            if tier >= 5 {
                for (i, ch) in "ODDLY".enumerated() {
                    let x = 6 + i * 6, top = 52 - i % 2
                    c.text(String(ch), x, top, 0xFFFFFF)
                    for dx in 0..<3 { c.px(x + dx, top - 5, 0x8A7F62) }
                }
            }
        case .musicQuarter: break
        case .castleTown:
            for x in 0..<PixelCanvas.width {
                let top = B + max(0, 38 - abs(x - 100) * 2 / 3)
                c.vline(x, B, top, 0x9AA7BF)
                if top - B > 30 { c.vline(x, top - 3, top, 0xF4F8FB) }
            }
            c.hills([(2, 20, 0.08, 0.0, 0x7FAF62)])
        case .scholarTown: c.hills([(3, 22, 0.05, 0.3, 0x8CC26A)])
        case .gardenTown: c.hills([(2, 21, 0.1, 0.0, 0x5F9E4E)])
        case .harbor:
            sea(&c, top: 27)
            if tier >= 3 { ship(&c, 40, B + 10) }
        case .boardwalk:
            sea(&c, top: 26)
            c.fill(0, B, PixelCanvas.width, 3, 0xEBD9A8)
        case .countryside:
            for x in 0..<PixelCanvas.width {
                let far = Int(26 + 4 * sin(Double(x) * 0.04 + 1)), near = Int(21 + 3 * sin(Double(x) * 0.07 + 2.5))
                for y in B...max(B, far) {
                    var col: UInt32 = 0xA9D18A
                    if y <= near {
                        col = x < 90 ? (((x + y * 2) / 3) % 2 == 1 ? 0xD8C46A : 0x8CBF5E) : (y % 2 == 1 ? 0xC9A86A : 0x9C7A50)
                    }
                    if y == far { col = 0x7FAF55 }
                    c.px(x, y, col)
                }
            }
        }
    }

    // MARK: Shared pieces

    private static func sea(_ c: inout PixelCanvas, top: Int) {
        c.fill(0, B, PixelCanvas.width, top - B, 0x5DA9D6)
        c.hline(0, PixelCanvas.width - 1, top - 1, 0x8CC8E8)
        for i in 0..<60 {
            let x = PixelCanvas.hash(i * 3) * PixelCanvas.width / 256
            let y = B + 1 + PixelCanvas.hash(i * 5 + 1) % (top - B - 3)
            c.hline(x, x + 2 + i % 3, y, 0xBFE3F5)
        }
    }

    private static func hazeSkyline(_ c: inout PixelCanvas, _ count: Int, horizon: Int, seed: Int = 3) {
        // Paler and lower than the near row, so the town keeps some sky.
        let col: UInt32 = 0xCBD5E1, win: UInt32 = 0xDCE3EC, tiers = min(count, 3)
        var x = 0
        while x < PixelCanvas.width {
            let w = 6 + PixelCanvas.hash(seed + x) % 7
            let h = 10 + PixelCanvas.hash(seed * 7 + x) % (6 + tiers * 4) - (horizon - B) / 2
            c.fill(x, horizon, w - 1, h, col)
            if h > 18 && PixelCanvas.hash(x) % 3 == 0 { c.vline(x + w / 2 - 1, horizon + h, horizon + h + 3, col) }
            for yy in stride(from: horizon + 4, to: horizon + h - 2, by: 3) {
                for xx in stride(from: x + 1, to: x + w - 2, by: 2) {
                    c.px(xx, yy, win)
                    if PixelCanvas.hash(xx * 13 + yy) < 70 { c.light(xx, yy, 0xE8C56A) }
                }
            }
            x += w
        }
    }

    private static func waterTower(_ c: inout PixelCanvas, _ cx: Int, _ y: Int, legs: Int = 0) {
        if legs > 0 {
            c.vline(cx - 2, y - legs, y - 1, C.k); c.vline(cx + 2, y - legs, y - 1, C.k)
            c.line(cx - 2, y - legs, cx + 2, y - 1, C.k)
        }
        c.sprite([".kkkkk.", "kMMMMMk", "kMmmmMk", "kMMMMMk", ".kMMMk.", ".k...k.", ".k...k."],
                 cx - 3, y, ["M": 0x8A5A34, "m": 0xB57D4C])
    }

    private static func rowHouse(_ i: Int, _ c: inout PixelCanvas, _ cx: Int, _ h: Int = 14) {
        let (bodyColor, shade) = C.pastel[i % 5]
        let top = c.block(cx - 5, 10, h, bodyColor, shade)
        c.gable(cx - 5, 10, top - 1, i % 2 == 1 ? C.red : 0x5B7FC4, i % 2 == 1 ? C.redD : 0x3F5E9A)
        c.windows(cx - 3, 6, B + 3, top - 2, dx: 3, dy: 4, seed: i)
    }

    // MARK: Metropolis

    private static func cityTower(_ k: Int, _ c: inout PixelCanvas, _ cx: Int, _ tier: Int) {
        let specs: [(w: Int, h0: Int, dh: Int, body: UInt32, shade: UInt32, style: String)] = [
            (16, 18, 2, C.brick, C.brickD, "water"), (14, 16, 5, C.stone, C.stoneD, "setback"),
            (12, 16, 5, C.teal, C.tealD, "glass"), (16, 14, 4, C.brick, C.brickD, "water"),
            (12, 16, 4, C.steel, C.steelD, "antenna"), (14, 14, 4, C.darkG, C.darkGD, "glass"),
        ]
        let s = specs[k]
        // What sits on the roof, so the whole tower stays under the lot's cap.
        let extra: Int
        switch s.style {
        case "water": extra = 8
        case "setback" where tier >= 3: extra = 7 + tier + (tier >= 5 ? 5 : 0)
        case "antenna": extra = 6
        default: extra = 0
        }
        let cap = (lowLots.contains(cx) ? lowTop : ordinaryTop) - B
        let h = max(10, min(s.h0 + s.dh * (tier - 1), cap - extra)), x = cx - s.w / 2
        let top = c.block(x, s.w, h, s.body, s.shade, roof: s.shade)
        c.windows(x + 2, s.w - 4, B + 3, top - 3, dy: s.style == "water" ? 3 : 2, seed: k * 11 + tier)
        switch s.style {
        case "water": waterTower(&c, x + 4, top)
        case "setback" where tier >= 3:
            let t2 = c.block(x + 2, s.w - 4, 6 + tier, s.body, s.shade, base: top - 1)
            c.windows(x + 4, s.w - 8, top + 1, t2 - 2, dy: 2, seed: k + 5)
            if tier >= 5 { c.block(x + 4, s.w - 8, 5, s.body, s.shade, base: t2 - 1) }
        case "antenna":
            c.vline(x + s.w / 2, top, top + 5, C.k); c.light(x + s.w / 2, top + 5, 0xE0574A)
        case "glass": c.hline(x + 1, x + s.w - 2, top - 2, 0xBFE0EA)
        default: break
        }
    }

    /// Landmark: art-deco tower with a stepped crown and a spire.
    private static func decoTower(_ c: inout PixelCanvas, _ cx: Int, _ tier: Int) {
        let w = 13, body: UInt32 = 0xC9CED6, shade: UInt32 = 0x8C94A3
        // Grows to tier 4 only: crown and spire stay clear of the frame's top edge.
        var top = c.block(cx - w / 2, w, 24 + 2 * min(tier, 4), body, shade)
        c.windows(cx - w / 2 + 2, w - 4, B + 3, top - 2, dx: 2, dy: 2, seed: 7)
        for ww in [11, 9, 7, 5, 3] {
            top = c.block(cx - ww / 2, ww, 3, body, shade, base: top - 1)
            if ww >= 5 { c.px(cx, top - 2, C.glass); c.light(cx, top - 2) }
        }
        c.vline(cx, top - 1, min(PixelCanvas.height - 1, top + 6), shade)
    }

    // MARK: Launch Town

    private static func dish(_ c: inout PixelCanvas, _ cx: Int, _ base: Int) {
        c.sprite(["k....kk", "Wk.kkWk", "WWkWWk.", ".WWWk..", "..kSk..", "...S...", "..SSS.."],
                 cx - 3, base, ["W": 0xEDEDED, "S": 0x8A8F96])
    }
    private static func lab(_ c: inout PixelCanvas, _ cx: Int, w: Int = 16, h: Int = 16, body: UInt32 = 0xA7B5C2,
                            shade: UInt32 = 0x8494A3, dish withDish: Bool = true) {
        let top = c.block(cx - w / 2, w, h, body, shade, roof: shade)
        c.windows(cx - w / 2 + 2, w - 4, B + 4, top - 3, dx: 3, seed: cx)
        if withDish { dish(&c, cx + 2, top) }
    }
    private static func hangar(_ c: inout PixelCanvas, _ cx: Int) {
        let w = 22, h = 14, x = cx - w / 2
        for i in 0..<w {
            let t = abs(Double(i) - Double(w - 1) / 2) / (Double(w) / 2)
            let top = B + Int(Double(h) * max(0, 1 - t * t).squareRoot())
            c.vline(x + i, B, top, C.k)
            if 0 < i && i < w - 1 { c.vline(x + i, B, top - 1, i % 3 != 0 ? 0xC2C8CF : 0x9AA3AD) }
        }
        c.fill(cx - 4, B, 8, 7, 0x5C5F66)
    }
    private static func controlTower(_ c: inout PixelCanvas, _ cx: Int) {
        c.block(cx - 3, 6, 28, 0xC9CED6, 0x8C94A3)
        let top = c.block(cx - 5, 10, 5, C.teal, C.tealD, base: B + 27)
        c.windows(cx - 3, 7, B + 29, B + 31, dx: 2, lit: 1, seed: 9)
        c.vline(cx, top, top + 3, C.k); c.light(cx, top + 3, 0xE0574A)
    }
    private static func fuelTanks(_ c: inout PixelCanvas, _ cx: Int) {
        for (x, h) in [(cx - 6, 20), (cx + 1, 16)] {
            let top = c.block(x, 6, h, 0xEDEDED, 0xC9CED6)
            c.disc(x + 2, top - 1, 2, 0xEDEDED, ring: C.k, topOnly: true)
            c.hline(x + 1, x + 4, B + h / 2, C.red)
        }
    }
    /// Landmark: rocket on its gantry.
    private static func launchPad(_ c: inout PixelCanvas, _ cx: Int) {
        c.fill(cx - 12, B, 24, 3, 0x8A8F96)
        let x = cx - 9
        for y in B..<(B + 40) {
            c.px(x, y, 0xC0473A); c.px(x + 4, y, 0xC0473A)
            if (y - B) % 4 == 0 { c.hline(x, x + 4, y, 0xC0473A) } else { c.px(x + (y - B) % 4, y, 0xE07A5F) }
        }
        for y in stride(from: B + 8, to: B + 38, by: 8) { c.hline(x + 5, x + 7, y, 0xC0473A) }
        let base = B + 2, h = 30
        for y in base..<(base + h) {
            c.hline(cx - 2, cx + 2, y, C.k); c.hline(cx - 1, cx + 1, y, 0xF2F2EE); c.px(cx + 1, y, 0xD2D2CC)
        }
        for y in (base + h)..<(base + h + 5) {
            let r = (base + h + 4 - y) / 2
            c.hline(cx - r - 1, cx + r + 1, y, C.k); c.hline(cx - r, cx + r, y, C.red)
        }
        c.px(cx, base + h + 5, C.k)
        for s in [-1, 1] {
            for i in 0..<4 {
                let a = cx + s * 2, b = cx + s * (3 + (3 - i) / 2)
                c.hline(min(a, b), max(a, b), base + i, C.k)
            }
            c.px(cx + s * 3, base + 1, C.red); c.px(cx + s * 3, base + 2, C.red)
        }
        c.hline(cx - 1, cx + 1, base + h / 2, 0x3D405B); c.px(cx, base + h - 6, C.glass)
        c.light(x + 4, B + 40, 0xE0574A)
    }

    // MARK: Artist Hill

    private static func rowPair(_ i: Int, _ c: inout PixelCanvas, _ cx: Int) {
        rowHouse(i, &c, cx - 5, 15 + i % 3 * 2)
        rowHouse(i + 1, &c, cx + 5, 13 + (i + 1) % 3 * 2)
    }
    private static func museum(_ c: inout PixelCanvas, _ cx: Int) {
        let x = cx - 12
        let top = c.block(x, 24, 13, C.white, C.whiteD)
        for col in stride(from: x + 3, to: x + 22, by: 4) { c.vline(col, B, top - 3, 0xC9BFA8) }
        c.gable(x - 1, 26, top - 1, C.white, C.whiteD)
        c.disc(cx, top + 10, 6, C.teal, ring: C.k, topOnly: true)
        c.vline(cx, top + 17, top + 19, C.k)
    }
    /// Landmark: a giant paintbrush planted in the hill, still dripping.
    private static func bigBrush(_ c: inout PixelCanvas, _ cx: Int) {
        for y in B..<(B + 34) { c.hline(cx - 1, cx + 1, y, C.k); c.px(cx, y, 0xC0703A) }
        c.fill(cx - 2, B + 34, 5, 3, 0xA4A9AE); c.hline(cx - 3, cx + 3, B + 34, C.k)
        for (i, col) in [C.red, 0xF6D55C, 0x5B8FD0, 0xF29AB5, 0x63A84C].enumerated() {
            c.vline(cx - 2 + i, B + 37, B + 42 - abs(i - 2), col)
        }
        c.px(cx + 4, B + 30, 0x5B8FD0); c.px(cx + 5, B + 27, 0x5B8FD0)
        for (i, (dx, col)) in [(-7, C.red), (6, 0xF6D55C), (-5, 0x5B8FD0)].enumerated() {
            c.disc(cx + dx, B + 2 + i, 1, col)
        }
    }

    // MARK: Studio Lot

    private static func stage(_ n: String, _ c: inout PixelCanvas, _ cx: Int) {
        let x = cx - 10
        let top = c.block(x, 20, 15, 0xE8DCC0, 0xC9BB9A)
        for i in 0...20 {
            let t = abs(Double(i) - 10) / 10.5
            let y = top - 1 + Int(5 * max(0, 1 - t * t).squareRoot())
            c.vline(x + i, top - 1, y, C.k)
            if 0 < i && i < 20 { c.vline(x + i, top - 1, y - 1, 0xCBB993) }
        }
        c.fill(cx - 3, B + 5, 7, 7, 0x3D405B); c.text(n, cx - 1, B + 11, 0xF6D55C)
    }
    private static func studioOffice(_ c: inout PixelCanvas, _ cx: Int) {
        let top = c.block(cx - 7, 14, 20, C.white, C.whiteD)
        c.windows(cx - 5, 10, B + 3, top - 2, seed: 3)
        waterTower(&c, cx - 2, top)
    }
    /// Landmark: premiere theatre with a marquee and two searchlights.
    private static func palace(_ c: inout PixelCanvas, _ cx: Int) {
        let x = cx - 12
        let top = c.block(x, 24, 20, 0x9C3D2E, 0x7A2E22)
        c.gable(x - 1, 26, top - 1, 0xF6D55C, 0xD9C266)
        c.fill(x + 2, B + 11, 20, 4, 0xF6D55C); c.hline(x + 1, x + 22, B + 10, C.k); c.hline(x + 1, x + 22, B + 15, C.k)
        for i in stride(from: x + 2, to: x + 22, by: 2) { c.px(i, B + 16, 0xFFF2B0); c.light(i, B + 16, 0xFFF2B0) }
        for i in stride(from: x + 3, to: x + 21, by: 3) { c.px(i, B + 13, 0x3D405B) }
        c.fill(cx - 3, B, 6, 8, 0x5C2A22)
        for s in [-1, 1] {
            for d in 0..<5 {   // short: the rays stop inside the frame
                let bx = cx + s * (6 + d / 2), by = top + 12 + d
                c.px(bx, by, 0xFFF6D8); c.light(bx, by, 0xFFF0B8)
            }
        }
    }

    // MARK: Music Quarter

    private static func club(_ i: Int, _ c: inout PixelCanvas, _ cx: Int) {
        let colors: [(UInt32, UInt32)] = [(0x4A3B5C, 0x372B45), (0x6B4A3A, 0x523629), (0x3F5E9A, 0x2F4775)]
        let (bodyColor, shade) = colors[i % 3]
        let top = c.block(cx - 7, 14, 17 + i * 2, bodyColor, shade)
        c.windows(cx - 5, 10, B + 3, top - 6, dx: 3, dy: 3, seed: i)
        let neon: UInt32 = i % 2 == 1 ? 0xF29AB5 : 0x7FE0D0
        c.fill(cx - 5, top - 5, 10, 3, neon)
        for xx in (cx - 5)..<(cx + 5) { c.light(xx, top - 4, neon) }
        if i == 0 { c.sprite([".kk", ".kY", ".k.", "kk.", "kk."], cx + 4, top, ["Y": 0xF6D55C]) }
    }
    private static func speakers(_ c: inout PixelCanvas, _ cx: Int) {
        for (x, h) in [(cx - 4, 22), (cx + 4, 18)] {
            c.block(x - 3, 7, h, 0x2E2A30)
            for y in stride(from: B + 3, to: B + h - 2, by: 5) { c.disc(x, y, 2, 0x6F747C) }
        }
    }
    private static func radioTower(_ c: inout PixelCanvas, _ cx: Int, h: Int = 42) {
        for y in B..<(B + h) {
            let r = max(0, (B + h - y) / 8)
            c.px(cx - r, y, 0xC0473A); c.px(cx + r, y, 0xC0473A)
            if (y - B) % 5 == 0 { c.hline(cx - r, cx + r, y, 0xEDEDED) }
        }
        c.px(cx, B + h, 0xE0574A); c.light(cx, B + h, 0xFF5B4A)
    }
    private static func recordShop(_ c: inout PixelCanvas, _ cx: Int) {
        let top = c.block(cx - 8, 16, 16, 0xF2A541, 0xD08A2E)
        c.windows(cx - 6, 12, B + 3, B + 8, dx: 2, dy: 2, seed: 8)
        c.disc(cx, top + 5, 5, 0x2E2A30, ring: C.k); c.disc(cx, top + 5, 1, C.red)
    }
    /// Landmark: open-air band shell.
    private static func bandShell(_ c: inout PixelCanvas, _ cx: Int) {
        c.fill(cx - 14, B, 29, 4, 0x8A5A34); c.hline(cx - 14, cx + 14, B + 4, C.k)
        for (r, col) in [(16, C.k), (15, C.cream), (13, C.creamD), (11, C.cream), (9, C.creamD), (7, C.cream)] {
            c.disc(cx, B + 4, r, col, topOnly: true)
        }
        c.disc(cx, B + 4, 4, 0x3D405B, topOnly: true)
        for i in stride(from: -14, through: 14, by: 3) {
            c.light(cx + i, B + 4 + Int(Double(max(0, 256 - i * i)).squareRoot()) - 1, 0xF29AB5)
        }
    }

    // MARK: Castle Town

    private static func castleTower(_ c: inout PixelCanvas, _ cx: Int, _ h: Int, roof: UInt32 = 0x5B7FC4,
                                    dark: UInt32 = 0x3F5E9A, flag: UInt32 = C.red) {
        let top = c.block(cx - 4, 9, h, 0xB9B2A6, 0x948C80)
        for i in 0..<6 {
            c.hline(cx - 4 + i, cx + 4 - i, top + i, C.k)
            if i < 5 { c.hline(cx - 3 + i, cx + 3 - i, top + i, i % 2 == 0 ? roof : dark) }
        }
        c.vline(cx, top + 6, top + 10, C.k); c.fill(cx + 1, top + 8, 3, 2, flag)
        c.px(cx, B + h / 2, 0x3D405B); c.light(cx, B + h / 2)
    }
    private static func wall(_ c: inout PixelCanvas, _ x0: Int, _ x1: Int, h: Int = 11) {
        c.fill(x0, B, x1 - x0, h, 0xA59E92); c.hline(x0, x1 - 1, B + h, C.k)
        for x in stride(from: x0, to: x1, by: 3) {
            c.fill(x, B + h, 2, 2, 0xA59E92); c.px(x, B + h + 2, C.k); c.px(x + 1, B + h + 2, C.k)
        }
        for y in stride(from: B + 2, to: B + h, by: 3) {
            for x in stride(from: x0 + (y % 2) * 2, to: x1, by: 5) { c.hline(x, x + 1, y, 0x948C80) }
        }
    }
    /// Landmark: the castle keep with three spires.
    private static func keep(_ c: inout PixelCanvas, _ cx: Int) {
        wall(&c, cx - 16, cx + 16, h: 14)
        c.block(cx - 9, 18, 26, 0xB9B2A6, 0x948C80)
        castleTower(&c, cx - 6, 34); castleTower(&c, cx + 6, 30, roof: C.red, dark: C.redD)
        castleTower(&c, cx, 40, flag: 0xF6D55C)
    }

    // MARK: Scholar Town

    private static func hall(_ c: inout PixelCanvas, _ cx: Int, w: Int = 22, h: Int = 15) {
        let x = cx - w / 2
        let top = c.block(x, w, h, C.brick, C.brickD)
        for wx in stride(from: x + 2, to: x + w - 2, by: 4) {
            c.vline(wx, B + 4, B + 9, C.glass); c.vline(wx + 1, B + 4, B + 9, C.glass)
            c.light(wx, B + 6); c.light(wx + 1, B + 6)
        }
        c.gable(x - 1, w + 2, top - 1, 0x6F747C, 0x5A5F66)
        c.fill(cx - 2, B, 5, 8, C.white)
    }
    private static func library(_ c: inout PixelCanvas, _ cx: Int) {
        let top = c.block(cx - 10, 20, 15, C.stone, C.stoneD)
        for col in stride(from: cx - 8, to: cx + 9, by: 3) { c.vline(col, B, top - 3, C.white) }
        c.disc(cx, top, 6, 0x4FA89F, ring: C.k, topOnly: true); c.vline(cx, top + 7, top + 9, C.k)
    }
    private static func observatory(_ c: inout PixelCanvas, _ cx: Int) {
        let top = c.block(cx - 6, 13, 16, C.stone, C.stoneD)
        c.disc(cx, top, 6, 0xE1EAF3, ring: C.k, topOnly: true); c.vline(cx, top + 1, top + 6, 0x3D405B)
        c.line(cx, top + 3, cx + 5, top + 9, 0x6F747C)
    }
    /// Landmark: the college clock tower.
    private static func clockTower(_ c: inout PixelCanvas, _ cx: Int) {
        hall(&c, cx, w: 30, h: 13)
        let top = c.block(cx - 4, 9, 36, C.brick, C.brickD)
        c.disc(cx, top - 5, 3, C.cream, ring: C.k); c.px(cx, top - 4, C.k); c.px(cx + 1, top - 5, C.k)
        c.gable(cx - 5, 11, top - 1, 0x3F7A6A, 0x2F5F52); c.vline(cx, top + 6, top + 9, C.k)
        c.light(cx, top - 5, 0xFFF2B0)
    }

    // MARK: Garden Town

    private static func greenhouse(_ c: inout PixelCanvas, _ cx: Int, w: Int = 16, h: Int = 10) {
        let x = cx - w / 2
        let top = c.block(x, w, h, 0xCFEDE6, 0xB0D8CF)
        for gx in stride(from: x + 3, to: x + w - 1, by: 3) { c.vline(gx, B, top - 1, 0xF4F8FB) }
        c.gable(x, w, top - 1, 0xCFEDE6, 0xB0D8CF)
        for i in stride(from: x + 1, to: x + w - 1, by: 2) {
            c.px(i, B + 1, 0x63A84C); c.px(i, B + 2, i % 4 != 0 ? 0xF29AB5 : 0x63A84C)
        }
    }
    private static func topiaries(_ c: inout PixelCanvas, _ cx: Int) {
        for (x, s) in [(cx - 5, 1), (cx + 5, 0)] {
            c.vline(x, B, B + 6, 0x7A4B2A)
            c.disc(x, B + 10, 4, 0x3F7A3A, ring: C.k); c.disc(x, B + 17 + s * 2, 3, 0x63A84C, ring: C.k)
        }
    }
    private static func gazebo(_ c: inout PixelCanvas, _ cx: Int) {
        c.fill(cx - 8, B, 17, 3, C.white); c.hline(cx - 8, cx + 8, B + 3, C.k)
        for x in [cx - 7, cx - 2, cx + 2, cx + 7] { c.vline(x, B + 3, B + 13, C.white) }
        c.disc(cx, B + 13, 9, 0x63A84C, ring: C.k, topOnly: true); c.vline(cx, B + 23, B + 25, C.k)
        for x in stride(from: cx - 7, to: cx + 8, by: 2) { c.px(x, B + 14, 0xF29AB5) }
    }
    /// Landmark: a glass dome full of trees.
    private static func conservatory(_ c: inout PixelCanvas, _ cx: Int, r: Int = 18) {
        c.disc(cx, B, r, 0xCFEDE6, ring: C.k, topOnly: true)
        for rr in stride(from: 5, to: r, by: 5) {
            for a in stride(from: 0, through: 180, by: 3) {
                let t = Double(a) * .pi / 180
                c.px(cx + Int((Double(rr) * cos(t)).rounded()), B + Int((Double(rr) * sin(t)).rounded()), 0xF4F8FB)
            }
        }
        for a in stride(from: 20, through: 160, by: 20) {
            let t = Double(a) * .pi / 180
            c.line(cx, B, cx + Int((Double(r - 1) * cos(t)).rounded()), B + Int((Double(r - 1) * sin(t)).rounded()), 0xF4F8FB)
        }
        for (i, h) in [(-9, 6), (-3, 10), (4, 8), (10, 5)] {
            c.disc(cx + i, B + h, 3, 0x63A84C); c.px(cx + i + 1, B + h + 1, 0x93CF63)
        }
        c.vline(cx, B + r, B + r + 3, C.k); c.px(cx, B + r + 4, 0xF6D55C)
    }

    // MARK: Harbor

    private static func warehouse(_ c: inout PixelCanvas, _ cx: Int, _ col: UInt32 = 0x7F95B0, _ dark: UInt32 = 0x6C7F99) {
        let top = c.block(cx - 9, 18, 13, col, dark)
        c.gable(cx - 9, 18, top - 1, col, dark); c.fill(cx - 3, B, 6, 7, 0x5C5F66)
    }
    private static func containers(_ c: inout PixelCanvas, _ cx: Int, rows: Int = 5) {
        let cols: [UInt32] = [C.red, 0x5B8FD0, 0x63A84C, 0xF2A541, 0x9B6BD3]
        for row in 0..<rows {
            for i in 0..<3 {
                let x = cx - 8 + i * 5 + (row % 2) * 2
                c.fill(x, B + row * 3, 5, 3, C.k); c.fill(x, B + row * 3, 4, 2, cols[(i + row * 2) % 5])
            }
        }
    }
    private static func crane(_ c: inout PixelCanvas, _ cx: Int) {
        containers(&c, cx + 8, rows: 2)
        let orange: UInt32 = 0xE07A3A
        c.vline(cx - 4, B, B + 26, orange); c.vline(cx + 3, B, B + 26, orange)
        for y in stride(from: B + 4, to: B + 26, by: 6) { c.line(cx - 4, y, cx + 3, y + 5, orange) }
        c.hline(cx - 13, cx + 7, B + 26, C.k); c.hline(cx - 13, cx + 7, B + 27, orange)
        c.vline(cx - 10, B + 18, B + 25, 0x6F747C); c.fill(cx - 12, B + 15, 5, 3, 0x5B8FD0)
        c.light(cx + 7, B + 28, 0xE0574A)
    }
    private static func ship(_ c: inout PixelCanvas, _ cx: Int, _ base: Int) {
        for i in 0..<4 { c.hline(cx - 14 + i, cx + 14 - i / 2, base + i, i == 0 ? C.k : C.redD) }
        c.hline(cx - 11, cx + 12, base + 4, C.k)
        for (i, col) in [C.red, 0x5B8FD0, 0xF2A541, 0x63A84C, C.white].enumerated() { c.fill(cx - 10 + i * 4, base + 5, 4, 3, col) }
        c.block(cx + 9, 5, 7, C.white, C.whiteD, base: base + 4); c.light(cx + 10, base + 8)
    }
    /// Landmark: lighthouse on the breakwater.
    private static func lighthouse(_ c: inout PixelCanvas, _ cx: Int, h: Int = 36) {
        c.fill(cx - 8, B, 17, 3, 0xA4A9AE); c.hline(cx - 8, cx + 8, B + 3, C.k)
        for y in (B + 3)..<(B + h) {
            let r = 3 - (y - B) * 2 / h
            c.hline(cx - r - 1, cx + r + 1, y, C.k)
            c.hline(cx - r, cx + r, y, ((y - B) / 5) % 2 == 1 ? C.red : C.cream)
        }
        let top = B + h
        c.hline(cx - 3, cx + 3, top, C.k); c.fill(cx - 1, top + 1, 3, 3, 0xFFE58A)
        c.vline(cx - 2, top + 1, top + 3, C.k); c.vline(cx + 2, top + 1, top + 3, C.k)
        for i in 0..<3 { c.hline(cx - 2 + i, cx + 2 - i, top + 4 + i, i == 2 ? C.k : C.red) }
        for d in 3..<30 {                      // night beam, one side, widening
            for w in -(d / 9)...(d / 9) { c.light(cx + d, top + 2 + w, 0xFFF0B8) }
        }
    }

    // MARK: Boardwalk

    private static func bigTop(_ c: inout PixelCanvas, _ cx: Int) {
        c.fill(cx - 9, B, 19, 9, C.cream)
        for x in stride(from: cx - 8, to: cx + 9, by: 4) { c.vline(x, B, B + 8, C.red) }
        for i in 0..<10 {
            c.hline(cx - 10 + i, cx + 10 - i, B + 9 + i, i == 0 || i == 9 ? C.k : ((i / 2) % 2 == 1 ? C.red : C.cream))
        }
        c.vline(cx, B + 19, B + 22, C.k); c.fill(cx + 1, B + 20, 3, 2, 0xF6D55C)
        for x in stride(from: cx - 9, to: cx + 10, by: 2) { c.light(x, B + 9) }
    }
    private static func carousel(_ c: inout PixelCanvas, _ cx: Int) {
        c.fill(cx - 8, B, 17, 9, C.cream)
        for x in stride(from: cx - 7, to: cx + 8, by: 3) { c.vline(x, B, B + 8, 0xF6D55C) }
        for i in 0..<8 {
            c.hline(cx - 9 + i, cx + 9 - i, B + 9 + i, i == 0 || i == 7 ? C.k : (i % 2 == 1 ? C.red : C.cream))
        }
        c.vline(cx, B + 17, B + 19, C.k); c.px(cx, B + 20, C.red)
        for x in stride(from: cx - 8, to: cx + 9, by: 2) { c.light(x, B + 9) }
    }
    private static func dropTower(_ c: inout PixelCanvas, _ cx: Int) {
        c.fill(cx - 1, B, 3, 38, C.k); c.vline(cx, B, B + 37, C.white)
        c.fill(cx - 4, B + 24, 9, 3, 0x9B6BD3); c.hline(cx - 4, cx + 4, B + 27, C.k)
        c.px(cx, B + 38, 0xE0574A); c.light(cx, B + 38, 0xFF5B4A)
        for y in stride(from: B + 4, to: B + 36, by: 4) { c.light(cx, y, 0x7FE0D0) }
    }
    private static func coaster(_ c: inout PixelCanvas, _ cx: Int) {
        let x0 = cx - 15, x1 = cx + 16
        var prev: Int?
        for x in x0..<x1 {
            let s = Double(x - x0)
            let y = B + 16 + Int(9 * sin(s * 0.18) * (0.5 + 0.5 * cos(s * 0.05)))
            if x % 4 == 0 { c.vline(x, B, y - 1, C.white) }
            if let prev, abs(prev - y) > 1 { c.vline(x, min(prev, y), max(prev, y), C.red) }
            c.px(x, y, C.red); c.px(x, y - 1, C.redD)
            prev = y
        }
        c.fill(x0 + 10, B + 22, 3, 2, 0x5B8FD0); c.fill(x0 + 14, B + 22, 3, 2, 0xF6D55C)
    }
    private static func arcade(_ c: inout PixelCanvas, _ cx: Int) {
        let top = c.block(cx - 7, 14, 18, 0x9B6BD3, 0x7A52AE)
        c.fill(cx - 5, top - 7, 10, 5, 0x2E2A30); c.text("3", cx - 1, top - 3, 0x7FE0D0)
        for x in (cx - 5)..<(cx + 5) { c.light(x, top - 8, 0xF29AB5) }
        c.fill(cx - 2, B, 4, 6, 0x2E2A30)
    }
    /// Landmark: the Ferris wheel.
    private static func ferris(_ c: inout PixelCanvas, _ cx: Int, r: Int = 18) {
        let cy = B + 23
        func at(_ degrees: Double, _ radius: Int) -> (Int, Int) {
            let t = degrees * .pi / 180
            return (cx + Int((Double(radius) * cos(t)).rounded()), cy + Int((Double(radius) * sin(t)).rounded()))
        }
        for a in stride(from: 0, to: 360, by: 4) { let p = at(Double(a), r); c.px(p.0, p.1, C.white) }
        for k in 0..<8 { let p = at(Double(k * 45 + 10), r); c.line(cx, cy, p.0, p.1, 0xC9BFA8) }
        c.line(cx, cy, cx - 9, B, 0x8A8F96); c.line(cx, cy, cx + 9, B, 0x8A8F96)
        let cols: [UInt32] = [C.red, 0xF6D55C, 0x5B8FD0, 0xF29AB5, 0x63A84C, 0xF2A541, 0x9B6BD3, 0x4FA89F]
        for k in 0..<8 {
            let (gx, gy) = at(Double(k * 45 + 10), r)
            c.fill(gx - 1, gy - 3, 3, 3, cols[k]); c.px(gx, gy - 1, C.k)
        }
        c.disc(cx, cy, 1, C.red)
        let bulbs: [UInt32] = [C.lit, 0xF29AB5, 0x7FE0D0]
        for a in stride(from: 0, to: 360, by: 15) { let p = at(Double(a), r); c.light(p.0, p.1, bulbs[a / 15 % 3]) }
    }

    // MARK: Countryside

    private static func barn(_ c: inout PixelCanvas, _ cx: Int) {
        let top = c.block(cx - 8, 16, 13, 0xC0473A, C.redD)
        c.gable(cx - 9, 18, top - 1, 0x6F4A3A, 0x5A3A2C)
        c.fill(cx - 3, B, 6, 7, C.cream)
        c.line(cx - 3, B, cx + 2, B + 6, 0xC0473A); c.line(cx - 3, B + 6, cx + 2, B, 0xC0473A)
    }
    private static func silo(_ c: inout PixelCanvas, _ cx: Int, h: Int = 24) {
        let top = c.block(cx - 3, 7, h, 0xB8C0C8, 0x9098A2)
        for y in stride(from: B + 3, to: top, by: 4) { c.hline(cx - 2, cx + 2, y, 0x9098A2) }
        c.disc(cx, top - 1, 3, 0x8A929C, ring: C.k, topOnly: true)
    }
    private static func farmhouse(_ c: inout PixelCanvas, _ cx: Int) {
        let top = c.block(cx - 7, 14, 12, C.cream, C.creamD)
        c.gable(cx - 8, 16, top - 1, 0x5B7FC4, 0x3F5E9A)
        c.windows(cx - 5, 10, B + 5, B + 9, dx: 4, seed: 2)
        c.disc(cx + 10, B + 1, 3, 0xE8C66A, ring: C.k, topOnly: true)
    }
    private static func orchard(_ c: inout PixelCanvas, _ cx: Int) {
        for x in [cx - 6, cx + 2] {
            c.vline(x + 2, B, B + 8, 0x7A4B2A); c.disc(x + 2, B + 12, 5, 0x63A84C, ring: C.k)
            c.px(x + 1, B + 13, C.red); c.px(x + 4, B + 11, C.red); c.px(x + 2, B + 15, C.red)
        }
    }
    /// Landmark: the windmill.
    private static func windmill(_ c: inout PixelCanvas, _ cx: Int) {
        for y in B..<(B + 24) {
            let r = 4 - (y - B) / 6
            c.hline(cx - r - 1, cx + r + 1, y, C.k); c.hline(cx - r, cx + r, y, C.cream)
        }
        c.fill(cx - 1, B, 3, 4, 0x7A4B2A)
        let hx = cx, hy = B + 25
        for k in 0..<4 {
            let a = Double(k * 90 + 25) * .pi / 180
            let ca = cos(a), sa = sin(a)
            for d in 2..<15 {
                let x = hx + Int((Double(d) * ca).rounded()), y = hy + Int((Double(d) * sa).rounded())
                c.px(x, y, 0x8A5A34)
                if d > 4 {
                    for o in 1...2 {
                        c.px(x + Int((-sa * Double(o)).rounded()), y + Int((ca * Double(o)).rounded()),
                             (d + o) % 2 == 1 ? C.cream : C.creamD)
                    }
                }
            }
        }
        c.disc(hx, hy, 1, C.k)
    }
}
