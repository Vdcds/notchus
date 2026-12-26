import AppKit
import Foundation
import SQLite3

struct T3UsageWindow: Identifiable, Equatable {
    let id: String
    let kind: String // "session" or "weekly"
    let label: String
    let usedPercent: Double
    let resetsAt: Date?
    let windowDurationMins: Int?

    var remainingPercent: Double {
        max(0, min(100, 100 - usedPercent))
    }

    var resetCountdown: String? {
        guard let resetsAt else { return nil }
        let seconds = resetsAt.timeIntervalSinceNow
        if seconds <= 0 { return "Resetting" }
        let totalMinutes = Int(seconds / 60)
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let mins = totalMinutes % 60
        if days > 0 {
            return "\(days)d \(hours)h"
        }
        if hours > 0 {
            return "\(hours)h \(mins)m"
        }
        return "\(max(1, mins))m"
    }
}

struct T3ProviderLimit: Identifiable, Equatable {
    let id: String
    let displayName: String
    let status: String
    let checkedAt: Date?
    let windows: [T3UsageWindow]
    let needsUsageAccess: Bool

    var primaryWindow: T3UsageWindow? {
        windows.first(where: { $0.kind == "session" }) ?? windows.first
    }

    var weeklyWindow: T3UsageWindow? {
        windows.first(where: { $0.kind == "weekly" })
    }
}

struct T3AgentRun: Identifiable, Equatable {
    let id: String
    let threadId: String
    let threadTitle: String
    let projectTitle: String
    let status: String // running, completed, failed, cancelled, interrupted
    let provider: String
    let model: String?
    let startedAt: Date?
    let completedAt: Date?
    let hasPendingApproval: Bool

    var isRunning: Bool {
        status == "running"
    }

    var elapsedText: String {
        guard let start = startedAt else { return "" }
        let end = isRunning ? Date() : (completedAt ?? Date())
        let secs = max(0, Int(end.timeIntervalSince(start)))
        if secs < 60 { return "\(secs)s" }
        let mins = secs / 60
        let rem = secs % 60
        if mins < 60 { return "\(mins)m \(rem)s" }
        return "\(mins / 60)h \(mins % 60)m"
    }

    var cleanProviderName: String {
        switch provider.lowercased() {
        case "antigravity": return "Antigravity"
        case "codex": return "Codex"
        case "claudeagent", "claude": return "Claude"
        case "cursor": return "Cursor"
        case "opencode": return "OpenCode"
        default: return provider.capitalized
        }
    }
}

@MainActor
@Observable
final class T3CodeService {
    var providerLimits: [T3ProviderLimit] = []
    private(set) var lowLimits: [T3LowLimit] = []
    var activeRuns: [T3AgentRun] = []

    var activeThreads: [T3AgentRun] {
        var seen = Set<String>()
        return activeRuns.filter { seen.insert($0.threadId).inserted }
    }

    var recentRuns: [T3AgentRun] = []
    var pendingApprovalsCount: Int = 0
    var lastRefreshedAt: Date?

    @ObservationIgnored private var limitMonitor = T3LimitMonitor()
    @ObservationIgnored var onLowLimits: (([T3LowLimit]) -> Void)?
    @ObservationIgnored var onRunCompleted: ((T3AgentRun) -> Void)?
    @ObservationIgnored var onApprovalRequested: ((T3AgentRun) -> Void)?

    @ObservationIgnored private var hasLoadedInitialRuns = false
    @ObservationIgnored private var previouslyRunningByID: [String: T3AgentRun] = [:]
    @ObservationIgnored private var previouslyNotifiedApprovalThreads: Set<String> = []

    private let cachesURL: URL
    private let stateDBURL: URL
    private let bgQueue = DispatchQueue(label: "dev.betterdev.notchus.t3code", qos: .utility)
    @ObservationIgnored private nonisolated(unsafe) var dirWatcher: DispatchSourceFileSystemObject?
    @ObservationIgnored private nonisolated(unsafe) var dirFD: Int32 = -1
    private var pollTimer: Timer?

    private nonisolated(unsafe) static let isoFormatterWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private nonisolated(unsafe) static let isoFormatterStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.cachesURL = home.appendingPathComponent(".t3/caches", isDirectory: true)
        self.stateDBURL = home.appendingPathComponent(".t3/userdata/statev2.sqlite")

        startWatchingCaches()
        refresh()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    deinit {
        dirWatcher?.cancel()
        if dirFD >= 0 {
            close(dirFD)
        }
    }

    private func startWatchingCaches() {
        let fd = open(cachesURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        dirFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .extend, .attrib],
            queue: bgQueue
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshLimits()
            }
        }
        source.resume()
        dirWatcher = source
    }

    func refresh() {
        refreshLimits()
        refreshRuns()
    }

    func refreshLimits() {
        let dir = cachesURL
        bgQueue.async { [weak self] in
            let parsed = Self.loadLimitsFromCaches(directory: dir)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.providerLimits = parsed
                let result = self.limitMonitor.update(parsed)
                self.lowLimits = result.low
                self.lastRefreshedAt = Date()
                if !result.newlyLow.isEmpty { self.onLowLimits?(result.newlyLow) }
            }
        }
    }

    func refreshRuns() {
        let dbURL = stateDBURL
        bgQueue.async { [weak self] in
            let (active, recent, pendingCount, allFetched) = Self.loadRunsFromSQLite(dbURL: dbURL)
            Task { @MainActor [weak self] in
                guard let self else { return }

                if self.hasLoadedInitialRuns {
                    let activeIDs = Set(active.map(\.id))
                    let fetchedByID = Dictionary(uniqueKeysWithValues: allFetched.map { ($0.id, $0) })

                    // Detect any previously running T3 task that has now finished!
                    for (prevID, prevRun) in self.previouslyRunningByID where !activeIDs.contains(prevID) {
                        if let updated = fetchedByID[prevID], !updated.isRunning {
                            if updated.status == "completed" || updated.status == "failed" || updated.status == "interrupted" {
                                self.onRunCompleted?(updated)
                            }
                        } else {
                            // Run left active list without being in top 16 recent; emit completed fallback
                            let finished = T3AgentRun(
                                id: prevRun.id,
                                threadId: prevRun.threadId,
                                threadTitle: prevRun.threadTitle,
                                projectTitle: prevRun.projectTitle,
                                status: "completed",
                                provider: prevRun.provider,
                                model: prevRun.model,
                                startedAt: prevRun.startedAt,
                                completedAt: Date(),
                                hasPendingApproval: false
                            )
                            self.onRunCompleted?(finished)
                        }
                    }

                    // Detect newly arriving approval requests on active runs
                    let currentApprovalThreads = Set(active.filter(\.hasPendingApproval).map(\.threadId))
                    for run in active where run.hasPendingApproval && !self.previouslyNotifiedApprovalThreads.contains(run.threadId) {
                        self.onApprovalRequested?(run)
                    }
                    self.previouslyNotifiedApprovalThreads = currentApprovalThreads
                } else {
                    self.hasLoadedInitialRuns = true
                    self.previouslyNotifiedApprovalThreads = Set(active.filter(\.hasPendingApproval).map(\.threadId))
                }

                self.previouslyRunningByID = Dictionary(uniqueKeysWithValues: active.map { ($0.id, $0) })
                self.activeRuns = active
                self.recentRuns = recent
                self.pendingApprovalsCount = pendingCount
            }
        }
    }

    func openT3Code() {
        let candidates = [
            "/Applications/T3 Code (Beta).app",
            "/Applications/T3 Code (Alpha).app",
            "/Applications/T3 Code.app"
        ]
        for path in candidates where FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
            return
        }
    }

    // MARK: - Non-isolated Readers

    private nonisolated static func parseDate(_ str: String?) -> Date? {
        guard let str, !str.isEmpty else { return nil }
        return isoFormatterWithFractional.date(from: str) ?? isoFormatterStandard.date(from: str)
    }

    private nonisolated static func loadLimitsFromCaches(directory: URL) -> [T3ProviderLimit] {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [T3ProviderLimit] = []

        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            let enabled = (json["enabled"] as? Bool) ?? false
            let displayName = (json["displayName"] as? String) ?? file.deletingPathExtension().lastPathComponent
            let status = (json["status"] as? String) ?? "unknown"
            let usageDict = json["usageLimits"] as? [String: Any]

            guard enabled || (usageDict != nil && !((usageDict?["windows"] as? [[String: Any]]) ?? []).isEmpty) else {
                continue
            }
            guard let usageDict else { continue }

            let checkedAt = parseDate(usageDict["checkedAt"] as? String) ?? parseDate(json["checkedAt"] as? String)
            let needsAccess = (usageDict["needsUsageAccess"] as? Bool) ?? false
            let rawWindows = (usageDict["windows"] as? [[String: Any]]) ?? []

            var windows: [T3UsageWindow] = []
            for w in rawWindows {
                guard let id = w["id"] as? String,
                      let label = w["label"] as? String else { continue }
                let kind = (w["kind"] as? String) ?? "session"
                guard let used = w["usedPercent"] as? Double, used.isFinite else { continue }
                let resetsAt = parseDate(w["resetsAt"] as? String)
                let mins = w["windowDurationMins"] as? Int
                windows.append(
                    T3UsageWindow(
                        id: "\(file.lastPathComponent)-\(id)",
                        kind: kind,
                        label: label,
                        usedPercent: max(0, min(100, used)),
                        resetsAt: resetsAt,
                        windowDurationMins: mins
                    )
                )
            }

            if windows.isEmpty && !enabled { continue }

            results.append(
                T3ProviderLimit(
                    id: file.deletingPathExtension().lastPathComponent,
                    displayName: displayName,
                    status: status,
                    checkedAt: checkedAt,
                    windows: windows,
                    needsUsageAccess: needsAccess
                )
            )
        }

        // Keep stable, intuitive ordering: providers with active windows first, alphabetical
        return results.sorted { a, b in
            if a.windows.isEmpty != b.windows.isEmpty {
                return !a.windows.isEmpty
            }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    private nonisolated static func loadRunsFromSQLite(dbURL: URL) -> ([T3AgentRun], [T3AgentRun], Int, [T3AgentRun]) {
        guard FileManager.default.fileExists(atPath: dbURL.path) else {
            return ([], [], 0, [])
        }

        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(dbURL.path, &db, flags, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return ([], [], 0, [])
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 300)

        // 1. Check unresolved runtime requests (approvals / questions)
        var pendingByThread: Set<String> = []
        let pendingSQL = """
            SELECT DISTINCT thread_id
            FROM orchestration_v2_projection_runtime_requests
            WHERE resolved_at IS NULL AND status IN ('pending', 'open', 'requested')
            LIMIT 50;
            """
        var pendingStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, pendingSQL, -1, &pendingStmt, nil) == SQLITE_OK {
            while sqlite3_step(pendingStmt) == SQLITE_ROW {
                if let cStr = sqlite3_column_text(pendingStmt, 0) {
                    pendingByThread.insert(String(cString: cStr))
                }
            }
        }
        sqlite3_finalize(pendingStmt)

        // 2. Query active + recent runs (latest per thread + all running)
        let runsSQL = """
            SELECT
                r.run_id,
                r.thread_id,
                COALESCE(t.title, 'Untitled Thread') AS thread_title,
                COALESCE(p.title, 'Workspace') AS project_title,
                r.status,
                COALESCE(r.provider_instance_id, r.provider, 'agent') AS provider_name,
                json_extract(r.payload_json, '$.modelSelection.model') AS model_name,
                COALESCE(json_extract(r.payload_json, '$.startedAt'), r.requested_at) AS started_at,
                r.completed_at
            FROM orchestration_v2_projection_runs r
            LEFT JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id
            LEFT JOIN projection_projects p ON p.project_id = t.project_id
            WHERE (t.deleted_at IS NULL OR t.deleted_at = '')
            ORDER BY
                CASE WHEN r.status = 'running' THEN 0 ELSE 1 END,
                r.requested_at DESC
            LIMIT 16;
            """

        var stmt: OpaquePointer?
        var active: [T3AgentRun] = []
        var recent: [T3AgentRun] = []
        var allFetched: [T3AgentRun] = []
        var seenRecentThreads: Set<String> = []

        if sqlite3_prepare_v2(db, runsSQL, -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                let runId = columnString(stmt, 0) ?? UUID().uuidString
                let threadId = columnString(stmt, 1) ?? ""
                let threadTitle = columnString(stmt, 2) ?? "Untitled Thread"
                let projectTitle = columnString(stmt, 3) ?? "Workspace"
                let status = columnString(stmt, 4) ?? "unknown"
                let provider = columnString(stmt, 5) ?? "agent"
                let model = columnString(stmt, 6)
                let startedAt = parseDate(columnString(stmt, 7))
                let completedAt = parseDate(columnString(stmt, 8))

                let run = T3AgentRun(
                    id: runId,
                    threadId: threadId,
                    threadTitle: threadTitle,
                    projectTitle: projectTitle,
                    status: status,
                    provider: provider,
                    model: model,
                    startedAt: startedAt,
                    completedAt: completedAt,
                    hasPendingApproval: pendingByThread.contains(threadId)
                )

                allFetched.append(run)
                if run.isRunning {
                    active.append(run)
                } else if !seenRecentThreads.contains(threadId) && recent.count < 6 {
                    seenRecentThreads.insert(threadId)
                    recent.append(run)
                }
            }
        }
        sqlite3_finalize(stmt)

        return (active, recent, pendingByThread.count, allFetched)
    }

    private nonisolated static func columnString(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        guard let cStr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: cStr)
    }
}
