import Testing
import Foundation
@testable import CaptureRouter

struct CoreTests {
    @Test func sanitizeStripsAccentsAndSymbols() {
        #expect(Namer.sanitize("Plan de migración: Firewall (v2)!") == "plan-de-migracion-firewall-v2")
    }
    @Test func sanitizeLimitsLength() {
        #expect(Namer.sanitize(String(repeating: "palabra ", count: 30)).count <= 60)
    }
    @Test func fileNameFallbackAndSlug() {
        let d = Date(timeIntervalSince1970: 0)
        #expect(Namer.fileName(date: d, app: "Microsoft Teams", slug: "reunion", ext: "png").hasSuffix("_microsoft-teams_reunion.png"))
        #expect(Namer.fileName(date: d, app: nil, slug: nil, ext: "png").hasSuffix(".png"))
    }
    @Test func routerRulesThenDefault() {
        var s = AppSettings.makeDefault()
        let base = Destination(name: "Base", path: "/tmp/base"); s.destinations.append(base); s.defaultDestinationID = base.id
        let dev = Destination(name: "Dev", path: "/tmp/dev"); s.destinations.append(dev)
        s.rules = [Rule(kind: .app, match: "Xcode", destinationID: dev.id), Rule(kind: .keyword, match: "firewall", destinationID: dev.id)]
        #expect(Router.route(appName: "Xcode", bundleID: nil, text: "", settings: s)?.id == dev.id)
        #expect(Router.route(appName: "Safari", bundleID: nil, text: "Regla FIREWALL", settings: s)?.id == dev.id)
        #expect(Router.route(appName: "Safari", bundleID: nil, text: "nada", settings: s)?.id == s.defaultDestinationID)
    }
    @Test func moverAvoidsCollisionsAndNeverOverwrites() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dest = Destination(name: "t", path: dir.appending(path: "out").path)
        for i in 0..<2 {
            let src = dir.appending(path: "src\(i).png"); try Data([UInt8(i)]).write(to: src)
            _ = try Mover.move(src, to: dest, name: "a.png", monthly: false, date: Date())
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: dest.url.path).sorted()
        #expect(names == ["a-2.png", "a.png"])
    }
    @Test func heuristicSlugUsesTitleLines() {
        #expect(Namer.heuristicSlug("CI\nCorporate IT\nPrivado equipo\nfoo@bar.com") == "corporate-it-privado-equipo")
        #expect(Namer.heuristicSlug("12\n--") == nil)
    }
    @Test func installedAppsListsSomething() {
        let apps = InstalledApps.list()
        #expect(apps.count > 5)
        #expect(!apps.contains { $0.hasSuffix(".app") })
    }
    @Test func routerWithoutDestinationsReturnsNil() {
        #expect(Router.route(appName: "X", bundleID: nil, text: "", settings: .makeDefault()) == nil)
        #expect(AppSettings.makeDefault().needsSetup)
    }
}
