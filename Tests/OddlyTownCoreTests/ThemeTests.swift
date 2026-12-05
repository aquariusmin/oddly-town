import Foundation
import Testing
@testable import OddlyTownCore

/// Town themes (docs/DESIGN-TOWN-THEMES.md): kinds, choosing a block, placing blocks, growth.
@Suite struct ThemeTests {
    let hour = GrowthRules.hour
    let calendar = TestSupport.utc
    let engine = GrowthEngine(rules: .themed)

    // MARK: Classification

    @Test func kindsFromTheTable() {
        let classifier = ActivityClassifier()
        #expect(classifier.kind(forBundleID: "com.microsoft.Excel") == .work)
        #expect(classifier.kind(forBundleID: "com.tinyspeck.slackmacgap") == .work)
        #expect(classifier.kind(forBundleID: "com.kakao.KakaoTalkMac") == .chat)
        #expect(classifier.kind(forBundleID: "com.hnc.Discord") == .chat)
        #expect(classifier.kind(forBundleID: "com.apple.Safari") == .browser)
        #expect(classifier.kind(forBundleID: "com.google.Chrome.canary") == .browser)
        #expect(classifier.kind(forBundleID: "com.jetbrains.intellij") == .code)
        #expect(classifier.kind(forBundleID: "com.adobe.PremierePro.24") == .video)
        #expect(classifier.kind(forBundleID: "com.adobe.Photoshop") == .design)
        #expect(classifier.kind(forBundleID: "com.apple.iWork.Keynote") == .work)
        #expect(classifier.kind(forBundleID: "com.unity3d.UnityEditor5.x") == .worlds)
        #expect(classifier.kind(forBundleID: "com.apple.iCal") == .plan)
        #expect(classifier.kind(forBundleID: "com.example.unknown") == .other)
        #expect(classifier.kind(forBundleID: nil) == .other)
    }

    @Test func kindsKeepTheOldCategories() {
        // The kind table doesn't change which activity buildings an app unlocks.
        let classifier = ActivityClassifier()
        #expect(classifier.category(forBundleID: "com.hnc.Discord") == .entertainment)
        #expect(classifier.category(forBundleID: "com.kakao.KakaoTalkMac") == .other)
    }

    @Test func overridesWin() {
        let classifier = ActivityClassifier(overrides: ["com.apple.Safari": .development],
                                            kindOverrides: ["com.example.Tool": .music])
        #expect(classifier.kind(forBundleID: "com.example.tool") == .music)
        #expect(classifier.kind(forBundleID: "com.apple.safari") == .code, "a category override counts as its usual kind")
    }

    @Test func everyNonNeutralKindHasItsOwnTheme() {
        let themes = ActivityKind.allCases.compactMap(\.theme)
        #expect(themes.count == 10)
        #expect(Set(themes).count == 10)
        #expect(!themes.contains(.countryside))
        #expect(ActivityKind.browser.theme == nil && ActivityKind.other.theme == nil)
    }

    @Test func accumulatorCarriesTheKind() {
        var acc = ActivityAccumulator()
        let t0 = TestSupport.date(day: 1, hour: 9)
        _ = acc.switchTo(.productivity, kind: .chat, at: t0)
        let credit = acc.switchTo(nil, at: t0.addingTimeInterval(60))
        #expect(credit == ActivityCredit(category: .productivity, seconds: 60, kind: .chat))
        _ = acc.switchTo(.development, at: t0)
        #expect(acc.checkpoint(at: t0.addingTimeInterval(10), isIdle: false)?.kind == .code)
    }

    // MARK: Choosing a theme

    @Test func leadingKindPicksTheTheme() {
        let theme = ThemePlanner.theme(window: [.work: 5 * hour, .chat: 3 * hour, .browser: 20 * hour],
                                       growth: 15 * hour, previous: nil)
        #expect(theme == .metropolis)
    }

    @Test func mostlyNeutralTimeIsCountryside() {
        // 3h themed of 15h growth = 20% < 25%.
        #expect(ThemePlanner.theme(window: [.work: 3 * hour, .browser: 12 * hour], growth: 15 * hour, previous: nil) == .countryside)
        #expect(ThemePlanner.theme(window: [:], growth: 15 * hour, previous: .harbor) == .countryside)
        #expect(ThemePlanner.theme(window: [.work: 4 * hour], growth: 15 * hour, previous: nil) == .metropolis)
    }

    @Test func tiesKeepThePreviousTheme() {
        let window: [ActivityKind: TimeInterval] = [.chat: 2 * hour, .play: 2 * hour]
        #expect(ThemePlanner.theme(window: window, growth: hour, previous: .boardwalk) == .boardwalk)
        #expect(ThemePlanner.theme(window: window, growth: hour, previous: .harbor) == .harbor)
        #expect(ThemePlanner.theme(window: window, growth: hour, previous: .metropolis) == .harbor, "table order")
    }

    @Test func shareIsOfThemedTime() throws {
        let lead = try #require(ThemePlanner.lead(window: [.chat: 3 * hour, .work: hour, .browser: 9 * hour],
                                                  growth: hour, previous: nil))
        #expect(lead.theme == .harbor)
        #expect(TestSupport.isClose(lead.share, 0.75))
    }

    // MARK: Placing blocks

    @Test func blocksFillLotsFromTheMiddle() {
        let layout = ThemePlanner.layout([.metropolis, .harbor, .metropolis])
        #expect(layout.map(\.lot) == [0, 1, 2])
        #expect(layout.map(\.index) == [0, 0, 1])
        #expect(layout.map(\.tier) == [2, 1, 2])
        #expect(ThemePlanner.lotCenters[0] == 70)
    }

    @Test func fifthBlockOfAThemeIsTheLandmarkInTheCentre() {
        let blocks: [TownTheme] = [.harbor, .metropolis, .metropolis, .metropolis, .metropolis, .metropolis]
        let layout = ThemePlanner.layout(blocks)
        let landmark = layout.filter(\.isLandmark)
        #expect(landmark.count == 1)
        #expect(landmark.first?.theme == .metropolis)
        #expect(landmark.first?.lot == 0)
        #expect(layout[0].lot == 5, "the first block moved to the landmark's lot")
        #expect(Set(layout.map(\.lot)).count == layout.count)
    }

    @Test func atMostSevenBlocksAreShown() {
        #expect(ThemePlanner.layout(Array(repeating: .countryside, count: 9)).count == 7)
    }

    @Test func backdropsPutWaterFirstAndTheLeaderLast() {
        #expect(ThemePlanner.backdrops([.metropolis, .harbor, .metropolis, .harbor, .metropolis]) == [.harbor, .metropolis])
        #expect(ThemePlanner.backdrops([.gardenTown, .countryside, .gardenTown, .countryside, .scholarTown])
                == [.gardenTown, .countryside], "tie goes to the most recent")
        #expect(ThemePlanner.backdrops([.metropolis, .harbor]).isEmpty, "needs 2 blocks")
    }

    @Test func nextLotIsTheFirstFree() {
        #expect(ThemePlanner.nextLot(after: []) == 0)
        #expect(ThemePlanner.nextLot(after: ThemePlanner.layout([.harbor, .harbor])) == 2)
        #expect(ThemePlanner.nextLot(after: ThemePlanner.layout(Array(repeating: .harbor, count: 7))) == nil)
    }

    // MARK: Growth

    @Test func themedRulesHaveTenLevels() {
        #expect(GrowthRules.themed.maxLevel == 10)
        #expect(engine.level(of: TownState(growthSeconds: 280 * hour)) == 10)
        #expect(engine.level(of: TownState(growthSeconds: 279 * hour)) == 9)
        #expect(GrowthEngine().blockCount(forLevel: 3) == 0, "standard rules build no blocks")
        #expect(engine.blockCount(forLevel: 4) == 1)
        #expect(engine.blockCount(forLevel: 10) == 7)
    }

    @Test func standardRulesNeverBuild() {
        let state = GrowthEngine().advancing(TownState(growthSeconds: 100 * hour), by: 60,
                                             now: TestSupport.date(day: 1, hour: 9), calendar: calendar)
        #expect(state.blocks.isEmpty)
    }

    @Test func levelUpBuildsFromTheWindowAndResetsIt() {
        var state = TownState(growthSeconds: 14 * hour, kindSeconds: [.work: hour])
        state = engine.recordingActivity(state, category: .productivity, seconds: 5 * hour, kind: .chat)
        state.levelGrowthSeconds = 8 * hour
        state = engine.advancing(state, by: hour, now: TestSupport.date(day: 1, hour: 9), calendar: calendar)
        #expect(engine.level(of: state) == 4)
        #expect(state.blocks == [.harbor])
        #expect(state.levelKindSeconds.isEmpty)
        #expect(state.levelGrowthSeconds == 0)
        #expect(state.kindSeconds[.chat] == 5 * hour, "lifetime totals stay")
        #expect(state.activitySeconds[.productivity] == 5 * hour)
    }

    @Test func oldSavesUseTheirCategoryTotals() {
        // Saved before 0.4: 20h of growth, mostly productivity, no kinds yet.
        let old = TownState(growthSeconds: 33 * hour, activitySeconds: [.productivity: 30 * hour, .development: 5 * hour])
        let state = engine.advancing(old, by: 60, now: TestSupport.date(day: 1, hour: 9), calendar: calendar)
        #expect(engine.level(of: state) == 5)
        #expect(state.blocks == [.metropolis, .metropolis])
    }

    @Test func trackingOffBuildsCountryside() {
        let state = engine.advancing(TownState(growthSeconds: 15 * hour - 1), by: 60,
                                     now: TestSupport.date(day: 1, hour: 9), calendar: calendar)
        #expect(state.blocks == [.countryside])
    }

    @Test func blocksNeverChangeOnceBuilt() {
        var state = TownState(growthSeconds: 15 * hour, kindSeconds: [.work: hour], blocks: [.castleTown])
        state = engine.recordingActivity(state, category: .productivity, seconds: 50 * hour, kind: .work)
        state = engine.advancing(state, by: 60, now: TestSupport.date(day: 1, hour: 9), calendar: calendar)
        #expect(state.blocks == [.castleTown])
    }

    @Test func forecastShowsTheNextBlock() throws {
        var state = TownState(growthSeconds: 20 * hour, kindSeconds: [.work: hour], blocks: [.countryside])
        state = engine.recordingActivity(state, category: .other, seconds: 2 * hour, kind: .play)
        state.levelGrowthSeconds = 5 * hour
        let forecast = try #require(engine.nextBlockForecast(state))
        #expect(forecast.theme == .boardwalk)
        #expect(forecast.share == 1)
        #expect(engine.nextBlockForecast(TownState(growthSeconds: 300 * hour, blocks: Array(repeating: .harbor, count: 7))) == nil)
        #expect(GrowthEngine().nextBlockForecast(TownState(growthSeconds: 3 * hour)) == nil)
    }

    @Test func snapshotCarriesTheLayoutAndConstruction() {
        // Level 4 at 15h, Level 5 at 30h: 23h is past half way.
        let state = TownState(growthSeconds: 23 * hour, kindSeconds: [.work: hour], blocks: [.metropolis])
        let snapshot = TownSnapshot.make(state: state, engine: engine, now: TestSupport.date(day: 1, hour: 12), calendar: calendar)
        #expect(snapshot.blocks == ThemePlanner.layout([.metropolis]))
        #expect(snapshot.construction == 1)
        let early = TownSnapshot.make(state: TownState(growthSeconds: 16 * hour, kindSeconds: [.work: hour], blocks: [.metropolis]),
                                      engine: engine, now: TestSupport.date(day: 1, hour: 12), calendar: calendar)
        #expect(early.construction == nil)
    }

    @Test func forecastSaysWhereAndWhat() throws {
        // Level 4 with one Metropolis block, 23h of 15–30h: the site is up.
        var state = TownState(growthSeconds: 23 * hour, kindSeconds: [.work: hour], blocks: [.metropolis])
        state.levelKindSeconds = [.chat: 4 * hour, .work: hour]
        state.levelGrowthSeconds = 8 * hour
        let settled = try #require(engine.blockForecast(state))
        #expect(settled.theme == .harbor)
        #expect(settled.lot == 1)
        #expect(settled.pieceName == "warehouse")
        #expect(settled.isSettled)
        #expect(settled.text == "Being built left of the middle: a warehouse (Harbor, 80% of themed app time).")
        // A close race: the site is shown, the name isn't.
        state.levelKindSeconds = [.chat: 2 * hour, .work: 1.9 * hour]
        let open = try #require(engine.blockForecast(state))
        #expect(!open.isSettled)
        #expect(open.text.hasPrefix("Building site left of the middle"))
        // Before half way: just where it will go.
        state.growthSeconds = 16 * hour
        #expect(try #require(engine.blockForecast(state)).text.hasPrefix("Next building goes left of the middle"))
    }

    @Test func aLandmarkIsForecastInTheMiddle() {
        let blocks: [TownTheme] = [.countryside, .harbor, .harbor, .harbor, .harbor]
        let next = ThemePlanner.next(.harbor, after: blocks)
        #expect(next?.lot == 0)
        #expect(next?.pieceName == "lighthouse")
        #expect(ThemePlanner.next(.metropolis, after: blocks)?.lot == 5)
        #expect(ThemePlanner.pieceNames.count == TownTheme.allCases.count)
        #expect(ThemePlanner.pieceNames.values.allSatisfy { $0.count == ThemePlanner.lotCenters.count })
    }

    @Test func theSiteStandsWhereTheForecastSays() {
        // Four Harbor blocks: the fifth is the lighthouse, built in the middle.
        var state = TownState(growthSeconds: 0, kindSeconds: [.chat: hour], blocks: [.harbor, .harbor, .harbor, .harbor])
        state.growthSeconds = engine.rules.levelThresholds[5] + 1
        let half = (engine.rules.levelThresholds[6] - engine.rules.levelThresholds[5]) * 0.6
        state.growthSeconds += half
        state.levelKindSeconds = [.chat: 3 * hour]
        state.levelGrowthSeconds = 3 * hour
        let snapshot = TownSnapshot.make(state: state, engine: engine, now: TestSupport.date(day: 1, hour: 12), calendar: calendar)
        #expect(snapshot.construction == 0)
    }

    // MARK: Saving

    @Test func themeFieldsRoundTripAndOldFilesLoad() throws {
        var state = TownState(growthSeconds: 40 * hour, blocks: [.harbor, .metropolis])
        state.kindSeconds = [.chat: 100, .browser: 50]
        state.levelKindSeconds = [.work: 10]
        state.levelGrowthSeconds = 30
        let data = try JSONEncoder().encode(state)
        let restored = try JSONDecoder().decode(TownState.self, from: data)
        #expect(restored.blocks == state.blocks)
        #expect(restored.kindSeconds == state.kindSeconds)
        #expect(restored.levelKindSeconds == state.levelKindSeconds)
        #expect(restored.levelGrowthSeconds == 30)

        let old = Data(#"{"schemaVersion":2,"growthSeconds":100,"activitySeconds":{"creative":3000}}"#.utf8)
        let loaded = try JSONDecoder().decode(TownState.self, from: old)
        #expect(loaded.blocks.isEmpty && loaded.kindSeconds.isEmpty && loaded.levelGrowthSeconds == 0)

        let future = Data(#"{"blocks":["harbor","spaceStation"],"kindSeconds":{"chat":5,"telepathy":9}}"#.utf8)
        let newer = try JSONDecoder().decode(TownState.self, from: future)
        #expect(newer.blocks == [.harbor, .countryside], "unknown themes keep their place")
        #expect(newer.kindSeconds == [.chat: 5])
    }

    @Test func forgettingActivityKeepsPlacesButNotThemes() {
        let state = TownState(activitySeconds: [.creative: 10], kindSeconds: [.chat: 10], blocks: [.harbor, .metropolis])
        let forgotten = state.forgettingActivity()
        #expect(forgotten.blocks == [.countryside, .countryside])
        #expect(forgotten.kindSeconds.isEmpty && forgotten.activitySeconds.isEmpty && forgotten.levelKindSeconds.isEmpty)
    }

    @Test func journalNotesNewBlocks() {
        var watcher = JournalWatcher()
        #expect(watcher.changes(level: 4, unlocked: [], weather: .clear, snowedThisSeason: false, blocks: [.harbor]).isEmpty)
        let moments = watcher.changes(level: 8, unlocked: [], weather: .clear, snowedThisSeason: false,
                                      blocks: [.harbor, .metropolis, .harbor, .harbor, .harbor, .harbor])
        #expect(moments.filter { if case .built = $0 { return true } else { return false } }
                == [.built(.metropolis, nth: 0), .built(.harbor, nth: 1), .built(.harbor, nth: 2),
                    .built(.harbor, nth: 3), .built(.harbor, nth: 4)])
        #expect(JournalMoment.built(.harbor, nth: 4).text(names: [], variant: 0) == "The lighthouse lit up for the first time.")
        #expect(JournalMoment.built(.harbor, nth: 0).isMilestone)
        #expect(JournalMoment.built(.harbor, nth: 4).key.hasPrefix("block:"))
        for theme in TownTheme.allCases {
            let texts = [0, 1, 4].map { JournalMoment.built(theme, nth: $0).text(names: [], variant: 0) }
            #expect(Set(texts).count == 3, "\(theme) has first, later and landmark lines")
        }
    }

    @Test func journalNotesANewThemeSpot() {
        var watcher = JournalWatcher()
        func outings(_ blocks: [TownTheme]) -> [JournalMoment] {
            watcher.changes(level: 3 + blocks.count, unlocked: [], weather: .clear, snowedThisSeason: false, blocks: blocks)
                .filter { if case .outing = $0 { return true } else { return false } }
        }
        #expect(outings([]).isEmpty)                                   // first call only primes the watcher
        #expect(outings([.metropolis]) == [.outing(.metropolis)])      // Level 4: the first block leads
        #expect(outings([.metropolis, .metropolis]).isEmpty)           // same lead
        #expect(outings([.metropolis, .metropolis, .harbor]).isEmpty)
        #expect(outings([.metropolis, .metropolis, .harbor, .harbor]) == [.outing(.harbor)])   // tie: newest
        #expect(JournalMoment.outing(.harbor).text(names: [], variant: 0)
                == "A new path leads to a little jetty behind the houses.")
        #expect(JournalMoment.outing(.harbor).isMilestone)
        #expect(JournalMoment.outing(.harbor).key == "outing:harbor")
    }

    @Test func cypressesStandWhereThemesMeet() {
        let b = ThemePlanner.boundaries
        #expect(b(ThemePlanner.layout([])).isEmpty)
        #expect(b(ThemePlanner.layout(Array(repeating: .metropolis, count: 7))).isEmpty)
        // Lots 70 | 48: the midpoint 59 is on the side path's spot, so it moves behind the well.
        #expect(b(ThemePlanner.layout([.metropolis, .harbor])) == [ThemePlanner.boundaryClear])
        // Left to right: 27|48 (Garden|Harbor), 48|70 (Harbor|Metropolis), 70|92 (Metropolis|Garden).
        #expect(b(ThemePlanner.layout([.metropolis, .harbor, .gardenTown, .gardenTown])) == [37, 66, 81])
        // Harbor in the centre (70) between Metropolis at 48 and 92: one pair on each side.
        #expect(b(ThemePlanner.layout([.harbor, .metropolis, .metropolis])) == [ThemePlanner.boundaryClear, 81])
        // Neighbours of the same theme don't get one: Harbor 48 | Harbor 70 | Metropolis 92.
        #expect(b(ThemePlanner.layout([.harbor, .harbor, .metropolis])) == [81])
        for x in b(ThemePlanner.layout([.metropolis, .harbor, .castleTown, .boardwalk, .studioLot, .countryside, .harbor])) {
            #expect(!ThemePlanner.outingSpan.contains(x))
        }
    }

    @Test func theEaselStepsAsideForTheSpot() {
        func town(_ blocks: [TownTheme], _ features: Set<TownFeature>) -> TownSnapshot {
            TownSnapshot.make(level: 4, features: features, decor: DecorLayout(), phase: .day, lateNight: false, blocks: blocks)
        }
        #expect(town([.metropolis], [.artGarden]).spotBesideGarden)
        #expect(!town([.metropolis], []).spotBesideGarden)
        #expect(!town([], [.artGarden]).spotBesideGarden)               // no spot yet
        #expect(!town([.harbor], [.artGarden]).spotBesideGarden)        // the jetty's water stays
        #expect(!town([.artistHill], [.artGarden]).spotBesideGarden)    // easel in front of the mural
    }

    @Test func aChosenThemeBuildsTheNextBlocks() throws {
        let engine = GrowthEngine(rules: .themed)
        let level4 = engine.rules.levelThresholds[ThemePlanner.firstBlockLevel - 2]
        let level5 = engine.rules.levelThresholds[ThemePlanner.firstBlockLevel - 1]
        var state = TownState(kindSeconds: [.chat: 1], levelKindSeconds: [.chat: level4])
        state = engine.advancing(state, by: level4, now: Date(), applyDailyCap: false)
        #expect(state.blocks == [.harbor])                         // from app use
        state.chosenTheme = .castleTown
        let forecast = try #require(engine.blockForecast(state))
        #expect(forecast.theme == .castleTown && forecast.chosen)
        #expect(forecast.text.hasSuffix("(Castle Town, your choice)."))
        state.levelKindSeconds = [.chat: level5]                   // app use says Harbor; the choice wins
        state = engine.advancing(state, by: level5 - level4, now: Date(), applyDailyCap: false)
        #expect(state.blocks == [.harbor, .castleTown])
        #expect(state.chosenBlocks == [1])
        // Erasing activity history keeps the chosen block, not the one from app use.
        #expect(state.forgettingActivity().blocks == [.countryside, .castleTown])
        // Saved and loaded.
        let loaded = try JSONDecoder().decode(TownState.self, from: JSONEncoder().encode(state))
        #expect(loaded.chosenTheme == .castleTown && loaded.chosenBlocks == [1])
        // Older files have neither.
        let old = try JSONDecoder().decode(TownState.self, from: Data(#"{"blocks":["harbor"]}"#.utf8))
        #expect(old.chosenTheme == nil && old.chosenBlocks.isEmpty)
    }

    @Test func kindOverridesDecode() throws {
        let json = Data(#"{"kindOverrides":{"com.example.a":"music","com.example.b":"nonsense"}}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(settings.kindOverrides == ["com.example.a": .music])
    }
}
