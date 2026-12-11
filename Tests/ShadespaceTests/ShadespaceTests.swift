import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import Shadespace

final class LyricsTests: XCTestCase {
    func testParsesTimestampsAndSortsLines() {
        let lrc = """
        [00:12.50] Second
        [00:01.00][00:30.00] Chorus
        [ar: Someone]
        [01:05.25]Last
        """
        let lines = LyricsService.parse(lrc: lrc)
        XCTAssertEqual(lines.map(\.text), ["Chorus", "Second", "Chorus", "Last"])
        XCTAssertEqual(lines.last?.time ?? 0, 65.25, accuracy: 0.001)
    }

    func testCurrentLineLookup() {
        let lines = [LyricLine(time: 1, text: "a"), LyricLine(time: 5, text: "b"), LyricLine(time: 9, text: "c")]
        XCTAssertNil(lines.line(at: 0.5))
        XCTAssertEqual(lines.line(at: 1)?.text, "a")
        XCTAssertEqual(lines.line(at: 7)?.text, "b")
        XCTAssertEqual(lines.line(at: 100)?.text, "c")
        XCTAssertNil([LyricLine]().line(at: 3))
    }
}

final class NowPlayingTrackTests: XCTestCase {
    private func track(playing: Bool, position: Double = 10, duration: Double = 100) -> NowPlayingTrack {
        NowPlayingTrack(source: .spotify, title: "T", artist: "A", album: "B", isPlaying: playing,
                        positionSec: position, durationSec: duration, artworkURL: nil,
                        shuffle: false, repeatMode: .off)
    }

    func testPositionExtrapolatesOnlyWhilePlaying() {
        let start = Date()
        XCTAssertEqual(track(playing: true).position(at: start.addingTimeInterval(5), since: start), 15, accuracy: 0.001)
        XCTAssertEqual(track(playing: false).position(at: start.addingTimeInterval(5), since: start), 10, accuracy: 0.001)
    }

    func testPositionIsClampedToDuration() {
        let start = Date()
        XCTAssertEqual(track(playing: true, position: 95).position(at: start.addingTimeInterval(60), since: start), 100)
        XCTAssertEqual(track(playing: true).progress(at: start, since: start), 0.1, accuracy: 0.001)
    }

    func testSongIDIgnoresPlaybackState() {
        XCTAssertEqual(track(playing: true).songID, track(playing: false, position: 50).songID)
    }
}

@MainActor
final class SummarizerTextTests: XCTestCase {
    func testChunksRespectSizeAndKeepAllText() {
        let paragraph = String(repeating: "word ", count: 300) // 1500 chars
        let text = Array(repeating: paragraph, count: 10).joined(separator: "\n")
        let chunks = AISummarizer.chunks(of: text, size: 4000)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 4000 })
        XCTAssertEqual(chunks.joined(separator: "\n").count, text.count)
    }

    func testOversizedParagraphIsSplit() {
        let text = String(repeating: "x", count: 10_000)
        let chunks = AISummarizer.chunks(of: text, size: 3000)
        XCTAssertEqual(chunks.count, 4)
        XCTAssertEqual(chunks.map(\.count).reduce(0, +), 10_000)
    }

    func testDetectsDocumentLanguageByName() {
        XCTAssertEqual(AISummarizer.languageName(of: "Este documento explica cómo funciona la aplicación y sus módulos."), "Spanish")
        XCTAssertEqual(AISummarizer.languageName(of: "This document explains how the application and its modules work."), "English")
    }

    func testRecognizesSummarizableFiles() {
        XCTAssertTrue(AISummarizer.canSummarize(URL(fileURLWithPath: "/tmp/a.pdf")))
        XCTAssertTrue(AISummarizer.canSummarize(URL(fileURLWithPath: "/tmp/a.md")))
        XCTAssertTrue(AISummarizer.canSummarize(URL(fileURLWithPath: "/tmp/a.docx")))
        XCTAssertFalse(AISummarizer.canSummarize(URL(fileURLWithPath: "/tmp/a.png")))
    }
}

@MainActor
final class FileConverterTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func writePNG(named name: String) throws -> URL {
        let url = directory.appendingPathComponent(name)
        let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return url
    }

    func testPNGBecomesJPEGWithoutOverwriting() async throws {
        let png = try writePNG(named: "photo.png")
        // An existing "photo.jpg" must not be replaced
        try Data("keep".utf8).write(to: directory.appendingPathComponent("photo.jpg"))

        let result = await FileConverterStore.convertImage(at: png)
        let out = try result.get()
        XCTAssertEqual(out.lastPathComponent, "photo 2.jpg")
        let source = CGImageSourceCreateWithURL(out as CFURL, nil)
        XCTAssertEqual(source.flatMap { CGImageSourceGetType($0) } as String?, UTType.jpeg.identifier)
        XCTAssertEqual(try String(contentsOf: directory.appendingPathComponent("photo.jpg"), encoding: .utf8), "keep")
    }

    func testCanConvertOnlyImages() {
        XCTAssertTrue(FileConverterStore.canConvert(URL(fileURLWithPath: "/tmp/a.heic")))
        XCTAssertFalse(FileConverterStore.canConvert(URL(fileURLWithPath: "/tmp/a.pdf")))
    }
}

final class StatusModelTests: XCTestCase {
    func testWeatherSymbols() {
        func snapshot(_ code: Int, day: Bool = true) -> WeatherSnapshot {
            WeatherSnapshot(temperature: 20, high: 22, low: 12, code: code, isDay: day, fahrenheit: false)
        }
        XCTAssertEqual(snapshot(0).symbol, "sun.max.fill")
        XCTAssertEqual(snapshot(0, day: false).symbol, "moon.stars.fill")
        XCTAssertEqual(snapshot(63).symbol, "cloud.rain.fill")
        XCTAssertEqual(snapshot(95).symbol, "cloud.bolt.rain.fill")
    }

    func testAirPodsSymbols() {
        XCTAssertEqual(AirPodsStatus(name: "AirPods Pro de Diego").symbol, "airpodspro")
        XCTAssertEqual(AirPodsStatus(name: "AirPods Max").symbol, "airpodsmax")
        XCTAssertEqual(AirPodsStatus(name: "WH-1000XM5").symbol, "headphones")
        XCTAssertFalse(AirPodsStatus(name: "X").hasBattery)
    }
}

@MainActor
final class DropRoutingTests: XCTestCase {
    func testSupportedZonesDependOnFileType() {
        let image = [URL(fileURLWithPath: "/tmp/photo.png")]
        let pdf = [URL(fileURLWithPath: "/tmp/paper.pdf")]
        let zip = [URL(fileURLWithPath: "/tmp/archive.zip")]
        // AirDrop takes any file when the Mac supports it
        let airDrop: Set<DropZone> = AirDropService.isAvailable ? [.airDrop] : []
        XCTAssertEqual(ModuleRegistry.supportedZones(for: image), Set<DropZone>([.convert, .tray]).union(airDrop))
        XCTAssertEqual(ModuleRegistry.supportedZones(for: pdf), Set<DropZone>([.summarize, .tray]).union(airDrop))
        XCTAssertEqual(ModuleRegistry.supportedZones(for: zip), Set<DropZone>([.tray]).union(airDrop))
        XCTAssertEqual(ModuleRegistry.supportedZones(for: []), [.tray])
    }
}

@MainActor
final class PomodoroTests: XCTestCase {
    func testCycleGoesFocusShortBreakThenLongBreakAfterFour() {
        let timer = PomodoroTimer(state: ShadespaceState(screen: NSScreen.screens[0]))
        timer.reset()
        var phases: [PomodoroPhase] = []
        for _ in 0..<8 {
            phases.append(timer.phase)
            timer.skip()
        }
        XCTAssertEqual(phases, [.focus, .shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak])
        // The eighth skip ended the long break: a new cycle starts
        XCTAssertEqual(timer.phase, .focus)
        XCTAssertEqual(timer.completedFocusSessions, 0)
    }

    func testPauseKeepsRemainingTime() {
        let timer = PomodoroTimer(state: ShadespaceState(screen: NSScreen.screens[0]))
        timer.reset()
        timer.focusMinutes = 25
        timer.startOrPause()
        XCTAssertTrue(timer.isRunning)
        timer.startOrPause()
        XCTAssertFalse(timer.isRunning)
        XCTAssertEqual(timer.remaining(at: Date().addingTimeInterval(600)), 25 * 60, accuracy: 1)
        timer.reset()
    }

    func testFormat() {
        XCTAssertEqual(PomodoroView.format(25 * 60), "25:00")
        XCTAssertEqual(PomodoroView.format(59.2), "1:00")
        XCTAssertEqual(PomodoroView.format(0), "0:00")
    }
}

final class HooksInstallerTests: XCTestCase {
    private var url: URL!

    override func setUpWithError() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("settings.json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    private func read() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    /// A settings file shaped like a real one: other keys and someone else's hooks.
    private func writeExisting() throws {
        let existing: [String: Any] = [
            "model": "opus",
            "hooks": [
                "PreToolUse": [["matcher": "Read", "hooks": [["type": "command", "command": "node other.js"]]]],
                "UserPromptSubmit": [["hooks": [["type": "command", "command": "node other.js"]]]],
            ],
        ]
        try JSONSerialization.data(withJSONObject: existing).write(to: url)
    }

    func testInstallMergesWithoutTouchingExistingHooks() throws {
        try writeExisting()
        let backup = try ClaudeCodeHooksInstaller.install(token: "abc", at: url)

        XCTAssertNotNil(backup)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup!.path))
        let settings = try read()
        XCTAssertEqual(settings["model"] as? String, "opus")
        let hooks = try XCTUnwrap(settings["hooks"] as? [String: Any])
        let pre = try XCTUnwrap(hooks["PreToolUse"] as? [[String: Any]])
        // Theirs, ours, and ours for Claude's questions
        XCTAssertEqual(pre.count, 3)
        XCTAssertEqual(pre[0]["matcher"] as? String, "Read")
        let ours = try XCTUnwrap((pre[1]["hooks"] as? [[String: Any]])?.first)
        XCTAssertEqual(ours["type"] as? String, "http")
        XCTAssertEqual(ours["url"] as? String, AgentHookServer.url)
        XCTAssertEqual((ours["headers"] as? [String: String])?["X-Shadespace-Token"], "abc")
        XCTAssertTrue(ClaudeCodeHooksInstaller.isInstalled(at: url))
    }

    func testReinstallReplacesOnlyItsOwnEntry() throws {
        try writeExisting()
        try ClaudeCodeHooksInstaller.install(token: "old", at: url)
        try ClaudeCodeHooksInstaller.install(token: "new", at: url)
        let hooks = try XCTUnwrap(try read()["hooks"] as? [String: Any])
        let pre = try XCTUnwrap(hooks["PreToolUse"] as? [[String: Any]])
        XCTAssertEqual(pre.count, 3)
        let header = (pre[1]["hooks"] as? [[String: Any]])?.first?["headers"] as? [String: String]
        XCTAssertEqual(header?["X-Shadespace-Token"], "new")
    }

    func testUninstallRestoresTheOriginalHooks() throws {
        try writeExisting()
        try ClaudeCodeHooksInstaller.install(token: "abc", at: url)
        try ClaudeCodeHooksInstaller.uninstall(at: url)

        let settings = try read()
        let hooks = try XCTUnwrap(settings["hooks"] as? [String: Any])
        XCTAssertEqual(Set(hooks.keys), ["PreToolUse", "UserPromptSubmit"])
        XCTAssertEqual((hooks["PreToolUse"] as? [[String: Any]])?.count, 1)
        XCTAssertFalse(ClaudeCodeHooksInstaller.isInstalled(at: url))
    }

    func testUninstallWithoutOurHooksLeavesTheFileAlone() throws {
        try writeExisting()
        let before = try Data(contentsOf: url)
        XCTAssertNil(try ClaudeCodeHooksInstaller.uninstall(at: url))
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testInstallCreatesTheFileWhenMissing() throws {
        XCTAssertNil(try ClaudeCodeHooksInstaller.install(token: "abc", at: url))
        XCTAssertTrue(ClaudeCodeHooksInstaller.isInstalled(at: url))
    }
}

final class AgentEventTests: XCTestCase {
    private func event(_ object: [String: Any]) -> AgentEvent {
        var payload: [String: Any] = ["session_id": "s1", "cwd": "/Users/me/shadespace"]
        payload.merge(object) { $1 }
        return AgentEvent(json: try! JSONSerialization.data(withJSONObject: payload))!
    }

    func testEditStepCountsLines() {
        let edit = event(["hook_event_name": "PostToolUse", "tool_name": "Edit",
                          "tool_input": ["file_path": "/x/RootView.swift", "old_string": "a\nb\nc", "new_string": "a\nb\nc\nd\ne"]])
        XCTAssertEqual(edit.toolStep(withChanges: true), "Edit · RootView.swift +5 −3")
        XCTAssertEqual(edit.toolStep(withChanges: false), "Edit · RootView.swift")
        XCTAssertEqual(edit.projectName, "shadespace")
    }

    func testOtherToolSteps() {
        XCTAssertEqual(event(["hook_event_name": "PreToolUse", "tool_name": "Bash",
                              "tool_input": ["command": "npm test", "description": "Run tests"]]).toolStep(withChanges: false),
                       "Bash · Run tests")
        XCTAssertEqual(event(["hook_event_name": "PostToolUse", "tool_name": "Write",
                              "tool_input": ["file_path": "/a/b.md", "content": "1\n2\n"]]).toolStep(withChanges: true),
                       "Write · b.md +2")
        XCTAssertEqual(event(["hook_event_name": "PreToolUse", "tool_name": "mcp__github__create_issue"]).toolStep(withChanges: false),
                       "create_issue · github")
    }

    func testRejectsPayloadsWithoutSession() {
        XCTAssertNil(AgentEvent(json: Data(#"{"hook_event_name":"Stop"}"#.utf8)))
    }

    func testHTTPRequestNeedsTheWholeBody() {
        let body = #"{"a":1}"#
        let head = "POST /claude-code HTTP/1.1\r\nHost: 127.0.0.1\r\nX-Shadespace-Token: t\r\nContent-Length: \(body.utf8.count)\r\n\r\n"
        XCTAssertNil(HTTPRequest(Data((head + "{\"a\"").utf8)))
        let request = HTTPRequest(Data((head + body).utf8))
        XCTAssertEqual(request?.method, "POST")
        XCTAssertEqual(request?.path, "/claude-code")
        XCTAssertEqual(request?.headers["x-shadespace-token"], "t")
        XCTAssertEqual(request.map { String(decoding: $0.body, as: UTF8.self) }, body)
    }
}

@MainActor
final class AgentSessionStoreTests: XCTestCase {
    private func send(_ store: AgentSessionStore, _ name: String, _ extra: [String: Any] = [:], at date: Date) {
        var payload: [String: Any] = ["session_id": "s1", "cwd": "/p/app", "hook_event_name": name]
        payload.merge(extra) { $1 }
        store.apply(AgentEvent(json: try! JSONSerialization.data(withJSONObject: payload))!, at: date)
    }

    func testLifecycle() {
        let store = AgentSessionStore(state: ShadespaceState(screen: NSScreen.screens[0]))
        let now = Date()
        send(store, "SessionStart", at: now)
        XCTAssertEqual(store.sessions.first?.status, .idle)
        XCTAssertTrue(store.visibleSessions.isEmpty)

        send(store, "PreToolUse", ["tool_name": "Read", "tool_input": ["file_path": "/p/app/a.swift"]], at: now)
        XCTAssertEqual(store.primarySession?.status, .working)
        XCTAssertEqual(store.primarySession?.step, "Read · a.swift")

        send(store, "PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "rm x"]], at: now)
        XCTAssertTrue(store.needsInput)
        XCTAssertEqual(store.primarySession?.botMood, .needsYou)

        send(store, "Stop", at: now)
        XCTAssertEqual(store.primarySession?.botMood, .celebrate)

        send(store, "SessionEnd", ["reason": "other"], at: now)
        XCTAssertTrue(store.sessions.isEmpty)
    }
}

@MainActor
final class AgentVisibilityTests: XCTestCase {
    func testQuietSessionsLeaveTheNotch() {
        let store = AgentSessionStore(state: ShadespaceState(screen: NSScreen.screens[0]))
        let payload = #"{"session_id":"q","hook_event_name":"PreToolUse","tool_name":"Bash"}"#
        store.apply(AgentEvent(json: Data(payload.utf8))!, at: Date().addingTimeInterval(-11 * 60))
        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertTrue(store.visibleSessions.isEmpty)
    }
}

final class BotLifeTests: XCTestCase {
    func testDriftsWithTimeAndRecoversWhileAsleep() {
        let start = Date()
        var life = BotLife(happiness: 0.5, energy: 0.5, updatedAt: start)
        life.advance(to: start.addingTimeInterval(10 * 3600), asleep: false)
        XCTAssertEqual(life.happiness, 0.2, accuracy: 0.001)
        XCTAssertEqual(life.energy, 0.1, accuracy: 0.001)
        XCTAssertTrue(life.isGloomy)
        XCTAssertTrue(life.isTired)

        life.advance(to: start.addingTimeInterval(13 * 3600), asleep: true)
        XCTAssertEqual(life.energy, 0.7, accuracy: 0.001)
    }

    func testNeverDropsToZeroAndCapsAtOne() {
        var life = BotLife(happiness: 0.1, energy: 0.1, updatedAt: Date())
        life.advance(to: Date().addingTimeInterval(1000 * 3600), asleep: false)
        XCTAssertGreaterThan(life.happiness, 0)
        XCTAssertGreaterThan(life.energy, 0)
        for _ in 0..<20 { life.record(.focusCompleted) }
        XCTAssertEqual(life.happiness, 1)
    }
}

final class DiboLookTests: XCTestCase {
    private func date(_ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    func testSeasonsMatchTheWebsite() {
        XCTAssertEqual(DiboSeason.of(date(10, 31)), .halloween)
        XCTAssertEqual(DiboSeason.of(date(11, 2)), .halloween)
        XCTAssertEqual(DiboSeason.of(date(12, 24)), .xmas)
        XCTAssertEqual(DiboSeason.of(date(12, 31)), .newyear)
        XCTAssertEqual(DiboSeason.of(date(1, 5)), .xmas)
        XCTAssertEqual(DiboSeason.of(date(2, 14)), .valentine)
        XCTAssertEqual(DiboSeason.of(date(8, 1)), .summer)
        XCTAssertNil(DiboSeason.of(date(4, 10)))
    }

    func testEverySeasonHasTwoCostumes() {
        for season in [DiboSeason.halloween, .xmas, .newyear, .valentine, .summer] {
            XCTAssertEqual(DiboOutfit.pair(for: season).count, 2)
        }
    }

    func testHexColors() {
        let cyan = NSColor(BotColor.hex(0x00e5ff)).usingColorSpace(.sRGB)!
        XCTAssertEqual(cyan.redComponent, 0, accuracy: 0.01)
        XCTAssertEqual(cyan.greenComponent, 0xe5 / 255.0, accuracy: 0.01)
        XCTAssertEqual(cyan.blueComponent, 1, accuracy: 0.01)
    }
}

final class DiboHungerTests: XCTestCase {
    func testGetsHungryAndFeedingFillsHimUp() {
        let start = Date()
        var life = BotLife(happiness: 0.7, energy: 0.8, fullness: 0.8, updatedAt: start)
        life.advance(to: start.addingTimeInterval(5 * 3600), asleep: false)
        XCTAssertEqual(life.fullness, 0.3, accuracy: 0.001)
        XCTAssertTrue(life.isHungry)
        life.record(.fed)
        XCTAssertEqual(life.fullness, 0.65, accuracy: 0.001)
        XCTAssertFalse(life.isHungry)
    }

    func testOldSavesWithoutFullnessStillLoad() throws {
        let json = #"{"happiness":0.4,"energy":0.6,"updatedAt":0}"#
        let life = try JSONDecoder().decode(BotLife.self, from: Data(json.utf8))
        XCTAssertEqual(life.happiness, 0.4)
        XCTAssertEqual(life.fullness, 0.8)
    }
}

@MainActor
final class ApprovalTests: XCTestCase {
    private func permissionRequest(session: String = "s1", suggestions: Bool = true) -> Data {
        var payload: [String: Any] = [
            "session_id": session, "cwd": "/p/app", "hook_event_name": "PermissionRequest",
            "tool_name": "Bash", "tool_input": ["command": "npm test"],
        ]
        if suggestions {
            payload["permission_suggestions"] = [[
                "type": "addRules", "rules": [["toolName": "Bash", "ruleContent": "npm test"]],
                "behavior": "allow", "destination": "localSettings",
            ]]
        }
        return try! JSONSerialization.data(withJSONObject: payload)
    }

    private func decision(_ data: Data?) -> [String: Any]? {
        guard let data, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let output = object["hookSpecificOutput"] as? [String: Any] else { return nil }
        XCTAssertEqual(output["hookEventName"] as? String, "PermissionRequest")
        return output["decision"] as? [String: Any]
    }

    func testResponsesMatchTheHooksReference() {
        let approval = PendingApproval(event: AgentEvent(json: permissionRequest())!)
        XCTAssertEqual(approval.detail, "npm test")
        XCTAssertEqual(decision(approval.response(for: .allow))?["behavior"] as? String, "allow")
        XCTAssertNil(decision(approval.response(for: .allow))?["updatedPermissions"])
        XCTAssertEqual(decision(approval.response(for: .deny))?["behavior"] as? String, "deny")
        XCTAssertNotNil(decision(approval.response(for: .deny))?["message"])
        let always = decision(approval.response(for: .always))
        XCTAssertEqual(always?["behavior"] as? String, "allow")
        XCTAssertEqual((always?["updatedPermissions"] as? [[String: Any]])?.first?["destination"] as? String, "localSettings")
        XCTAssertNil(approval.response(for: .terminal))
    }

    func testAlwaysNeedsClaudeCodesSuggestions() {
        let approval = PendingApproval(event: AgentEvent(json: permissionRequest(suggestions: false))!)
        XCTAssertFalse(approval.canAlwaysAllow)
    }

    func testRequestWaitsForTheClick() async {
        let store = AgentSessionStore(state: ShadespaceState(screen: NSScreen.screens[0]))
        let body = permissionRequest()
        let response = Task { await store.handle(body) }
        while store.approvals.isEmpty { await Task.yield() }
        XCTAssertTrue(store.needsInput)
        store.decide(store.approvals[0], .allow)
        let result = await response.value
        XCTAssertEqual(decision(result)?["behavior"] as? String, "allow")
        XCTAssertTrue(store.approvals.isEmpty)
    }

    func testAnsweringInTheTerminalReleasesTheRequest() async {
        let store = AgentSessionStore(state: ShadespaceState(screen: NSScreen.screens[0]))
        let body = permissionRequest()
        let response = Task { await store.handle(body) }
        while store.approvals.isEmpty { await Task.yield() }
        // The tool ran: it was answered elsewhere
        let ran = #"{"session_id":"s1","hook_event_name":"PostToolUse","tool_name":"Bash"}"#
        store.apply(AgentEvent(json: Data(ran.utf8))!)
        let result = await response.value
        XCTAssertNil(result)
        XCTAssertTrue(store.approvals.isEmpty)
    }

    func testPermissionHookWaitsLongerThanTheNotch() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("settings.json")
        try ClaudeCodeHooksInstaller.install(token: "t", at: url)
        let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let hooks = try XCTUnwrap(settings["hooks"] as? [String: Any])
        let handler = ((hooks["PermissionRequest"] as? [[String: Any]])?.last?["hooks"] as? [[String: Any]])?.first
        XCTAssertGreaterThan(handler?["timeout"] as? Int ?? 0, Int(AgentSessionStore.approvalWait))
        let plain = (hooks["PreToolUse"] as? [[String: Any]])?.first { $0["matcher"] == nil }
        let other = (plain?["hooks"] as? [[String: Any]])?.first
        XCTAssertEqual(other?["timeout"] as? Int, ClaudeCodeHooksInstaller.timeout)
    }
}

@MainActor
final class QuestionTests: XCTestCase {
    private let body: Data = {
        let payload: [String: Any] = [
            "session_id": "s1", "cwd": "/p/app", "hook_event_name": "PreToolUse", "tool_name": "AskUserQuestion",
            "tool_input": ["questions": [
                ["question": "Which framework?", "header": "Framework", "multiSelect": false,
                 "options": [["label": "React", "description": "Component library"], ["label": "Vue"]]],
                ["question": "Which extras?", "header": "Extras", "multiSelect": true,
                 "options": [["label": "Tests"], ["label": "Docs"]]],
            ]],
        ]
        return try! JSONSerialization.data(withJSONObject: payload)
    }()

    private func output(_ data: Data?) -> [String: Any]? {
        guard let data, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object["hookSpecificOutput"] as? [String: Any]
    }

    func testAnswerMatchesTheHooksReference() throws {
        let question = try XCTUnwrap(PendingQuestion(event: AgentEvent(json: body)!))
        XCTAssertEqual(question.questions.count, 2)
        XCTAssertTrue(question.questions[1].multiSelect)

        let result = try XCTUnwrap(output(question.response(answers: [["React"], ["Tests", "Docs"]])))
        XCTAssertEqual(result["hookEventName"] as? String, "PreToolUse")
        XCTAssertEqual(result["permissionDecision"] as? String, "allow")
        let updated = try XCTUnwrap(result["updatedInput"] as? [String: Any])
        // The original questions are echoed back, with the answers keyed by question text
        XCTAssertEqual((updated["questions"] as? [[String: Any]])?.count, 2)
        XCTAssertEqual(updated["answers"] as? [String: String],
                       ["Which framework?": "React", "Which extras?": "Tests, Docs"])
    }

    func testIncompleteAnswersGoBackToTheTerminal() throws {
        let question = try XCTUnwrap(PendingQuestion(event: AgentEvent(json: body)!))
        XCTAssertNil(question.response(answers: nil))
        XCTAssertNil(question.response(answers: [["React"]]))
        XCTAssertNil(question.response(answers: [["React"], []]))
    }

    func testOtherToolsAreNotQuestions() {
        let bash = #"{"session_id":"s1","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        XCTAssertNil(PendingQuestion(event: AgentEvent(json: Data(bash.utf8))!))
    }

    func testQuestionWaitsForAnswers() async {
        let store = AgentSessionStore(state: ShadespaceState(screen: NSScreen.screens[0]))
        let request = body
        let response = Task { await store.handleQuestion(request) }
        while store.questions.isEmpty { await Task.yield() }
        store.answer(store.questions[0], with: [["Vue"], ["Docs"]])
        let result = await response.value
        let updated = output(result)?["updatedInput"] as? [String: Any]
        XCTAssertEqual(updated?["answers"] as? [String: String], ["Which framework?": "Vue", "Which extras?": "Docs"])
        XCTAssertTrue(store.questions.isEmpty)
    }

    func testInstallerAddsTheQuestionHook() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("settings.json")
        try ClaudeCodeHooksInstaller.install(token: "t", at: url)
        XCTAssertTrue(ClaudeCodeHooksInstaller.isInstalled(at: url))
        let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let pre = try XCTUnwrap((settings["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]])
        let ask = try XCTUnwrap(pre.first { $0["matcher"] as? String == "AskUserQuestion" })
        let handler = (ask["hooks"] as? [[String: Any]])?.first
        XCTAssertEqual(handler?["url"] as? String, "http://127.0.0.1:47823/claude-code/ask")
        // Reinstalling and uninstalling leave no duplicates behind
        try ClaudeCodeHooksInstaller.install(token: "t", at: url)
        let again = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(((again["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]])?.count, 2)
        try ClaudeCodeHooksInstaller.uninstall(at: url)
        XCTAssertFalse(ClaudeCodeHooksInstaller.isInstalled(at: url))
    }

    func testNarrationNamesTheFileAndSkipsQuestions() throws {
        func event(_ tool: String, _ input: [String: Any]) throws -> AgentEvent {
            let body: [String: Any] = ["hook_event_name": "PreToolUse", "session_id": "s",
                                       "tool_name": tool, "tool_input": input]
            return try XCTUnwrap(AgentEvent(json: JSONSerialization.data(withJSONObject: body)))
        }
        let edit = try XCTUnwrap(AgentNarration.line(for: event("Edit", ["file_path": "/a/RootView.swift"])))
        XCTAssertEqual(edit.kind, "edit")
        XCTAssertTrue(edit.text.hasSuffix("RootView.swift"))
        XCTAssertEqual(AgentNarration.line(for: try event("MultiEdit", [:]))?.kind, "edit")
        XCTAssertNil(AgentNarration.line(for: try event("AskUserQuestion", [:])))
    }
}
