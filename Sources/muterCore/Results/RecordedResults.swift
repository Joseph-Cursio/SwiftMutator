import Foundation

/// What a results file recorded, read leniently: a line that doesn't read (the last line of a run killed while
/// writing it, NUL padding after a power loss, a garbled line) is skipped and its number kept, never fatal. Only a
/// file with no header, or one a newer SwiftMutator wrote, is refused. Reading takes no lock, so it reads a file a
/// run is still writing.
struct RecordedResults {
    /// One session of mutation testing in the file: its header, its end line if it wrote one, and when its last
    /// mutant finished.
    struct Session: Equatable {
        var header: ResultsHeader
        var end: ResultsEnd?
        var lastFinishedAt: Date?

        /// The end line's test duration; without one, from the session's start to its last mutant's finish.
        var testDuration: TimeInterval {
            if let end {
                return end.testDurationSeconds
            }
            guard let lastFinishedAt else { return 0 }
            return max(lastFinishedAt.timeIntervalSince(header.startedAt), 0)
        }
    }

    private(set) var sessions: [Session] = []
    /// Every session's control runs, in file order.
    private(set) var controlRuns: [ControlRunResult] = []
    /// Each key's last record, unless a `retired` line after it retired the key.
    private(set) var latest: [MutantKey: MutantResult] = [:]
    /// Each mutant's property rerun, by key, for its result in `latest`: the last line of its kind after the mutant's
    /// last `mutant` line, which sets aside any before it (`PropertyRerunResult`).
    private(set) var propertyReruns: [MutantKey: PropertyRerunResult] = [:]
    /// Each survivor's property reruns, by key, for its result in `latest`, kept as `propertyReruns` are
    /// (`PropertySurvivorRerunResult`).
    private(set) var propertySurvivorReruns: [MutantKey: PropertySurvivorRerunResult] = [:]
    /// Each kill by properties alone's example rerun, by key, for its result in `latest`, kept as `propertyReruns` are
    /// (`ExampleRerunResult`).
    private(set) var exampleReruns: [MutantKey: ExampleRerunResult] = [:]
    /// The 1-based numbers of the lines skipped: those that don't read as a record, and records of a session no
    /// earlier header started. Empty lines, and kinds of record this SwiftMutator doesn't know, aren't among them.
    private(set) var unreadableLines: [Int] = []
    /// Whether the file ends in a line without its line break that doesn't read, which is then the last of
    /// `unreadableLines`: SwiftMutator was stopped while writing it.
    private(set) var endsWithCutOffLine = false
    /// The record of a run that stopped before its first mutant, which a file holds with no header.
    private var stopped: ResultsStopped?

    var headers: [ResultsHeader] {
        sessions.map(\.header)
    }

    /// How long mutation testing took, over every session.
    var testDuration: TimeInterval {
        sessions.reduce(0) { $0 + $1.testDuration }
    }

    /// The results `data`, the contents of the file at `path`, recorded.
    static func read(_ data: Data, path: String) throws -> Self {
        var results = Self()
        let decoder = ResultsCoding.decoder
        let lines = data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        for (index, line) in lines.enumerated() where !line.isEmpty {
            if try !results.add(Data(line), path: path, using: decoder) {
                results.unreadableLines.append(index + 1)
            }
        }
        // The last line is empty when the file ends in a line break, and an empty line is never unreadable.
        results.endsWithCutOffLine = results.unreadableLines.last == lines.count
        guard !results.sessions.isEmpty else {
            if let stoppedRecord = results.stopped {
                throw ResultsFileError.stoppedBeforeFirstMutant(path: path, stoppedRecord)
            }
            throw ResultsFileError.notAResultsFile(path: path)
        }
        return results
    }

    /// Adds `line`'s record, or returns false if it doesn't read. A header a newer SwiftMutator wrote refuses the
    /// file, as the lines after it may mean something else.
    private mutating func add(_ line: Data, path: String, using decoder: JSONDecoder) throws -> Bool {
        guard let kind = try? decoder.decode(ResultsCoding.Kind.self, from: line).kind else { return false }
        switch kind {
        case "header":
            return try addHeader(line, path: path, using: decoder)

        case "mutant":
            return addMutant(line, using: decoder)

        case "retired":
            return addRetired(line, using: decoder)

        case "control":
            return addControlRun(line, using: decoder)

        case "propertyRerun", "propertySurvivorRerun", "exampleRerun":
            return addRerun(of: kind, line, using: decoder)

        case "stopped":
            guard let record = try? decoder.decode(ResultsStopped.self, from: line) else { return false }
            stopped = record

        case "end":
            return addEnd(line, using: decoder)

        default:
            // A kind of record a later SwiftMutator writes.
            break
        }
        return true
    }

    /// Adds the mutant line `line`, a new result for its key, or returns false if it doesn't read.
    private mutating func addMutant(_ line: Data, using decoder: JSONDecoder) -> Bool {
        guard let record = try? decoder.decode(MutantResult.self, from: line),
              let session = sessionIndex(record.session)
        else { return false }
        latest[record.key] = record
        // A new result: a rerun of the mutant's properties is of the result it followed.
        propertyReruns.removeValue(forKey: record.key)
        propertySurvivorReruns.removeValue(forKey: record.key)
        exampleReruns.removeValue(forKey: record.key)
        sessions[session].lastFinishedAt = max(sessions[session].lastFinishedAt ?? .distantPast, record.finishedAt)
        return true
    }

    /// Adds the `retired` line `line`, dropping its keys' records, or returns false if it doesn't read.
    private mutating func addRetired(_ line: Data, using decoder: JSONDecoder) -> Bool {
        guard let retired = try? decoder.decode(ResultsRetired.self, from: line),
              sessionIndex(retired.session) != nil
        else { return false }
        // In file order, so a key a later mutant line records again counts again.
        for key in retired.keys {
            latest.removeValue(forKey: key)
            propertyReruns.removeValue(forKey: key)
            propertySurvivorReruns.removeValue(forKey: key)
            exampleReruns.removeValue(forKey: key)
        }
        return true
    }

    /// Adds the control run's line `line`, or returns false if it doesn't read.
    private mutating func addControlRun(_ line: Data, using decoder: JSONDecoder) -> Bool {
        guard let record = try? decoder.decode(ControlRunResult.self, from: line),
              let session = sessionIndex(record.session)
        else { return false }
        controlRuns.append(record)
        sessions[session].lastFinishedAt = max(sessions[session].lastFinishedAt ?? .distantPast, record.finishedAt)
        return true
    }

    /// Adds the property rerun's line `line`, or returns false if it doesn't read.
    private mutating func addPropertyRerun(_ line: Data, using decoder: JSONDecoder) -> Bool {
        guard let record = try? decoder.decode(PropertyRerunResult.self, from: line),
              let session = sessionIndex(record.session)
        else { return false }
        // Of a result a later line retired, so of none: read, but kept for no result.
        if latest[record.key] != nil {
            propertyReruns[record.key] = record
        }
        sessions[session].lastFinishedAt = max(sessions[session].lastFinishedAt ?? .distantPast, record.finishedAt)
        return true
    }

    /// Adds `line`, a rerun's line of `kind`, which follows its mutant's, or returns false if it doesn't read.
    private mutating func addRerun(of kind: String, _ line: Data, using decoder: JSONDecoder) -> Bool {
        switch kind {
        case "propertyRerun": addPropertyRerun(line, using: decoder)
        case "propertySurvivorRerun": addPropertySurvivorRerun(line, using: decoder)
        default: addExampleRerun(line, using: decoder)
        }
    }

    /// Adds the example rerun's line `line`, or returns false if it doesn't read.
    private mutating func addExampleRerun(_ line: Data, using decoder: JSONDecoder) -> Bool {
        guard let record = try? decoder.decode(ExampleRerunResult.self, from: line),
              let session = sessionIndex(record.session)
        else { return false }
        // Of a result a later line retired, so of none: read, but kept for no result.
        if latest[record.key] != nil {
            exampleReruns[record.key] = record
        }
        sessions[session].lastFinishedAt = max(sessions[session].lastFinishedAt ?? .distantPast, record.finishedAt)
        return true
    }

    /// Adds the property survivor rerun's line `line`, or returns false if it doesn't read.
    private mutating func addPropertySurvivorRerun(_ line: Data, using decoder: JSONDecoder) -> Bool {
        guard let record = try? decoder.decode(PropertySurvivorRerunResult.self, from: line),
              let session = sessionIndex(record.session)
        else { return false }
        // Of a result a later line retired, so of none: read, but kept for no result.
        if latest[record.key] != nil {
            propertySurvivorReruns[record.key] = record
        }
        sessions[session].lastFinishedAt = max(sessions[session].lastFinishedAt ?? .distantPast, record.finishedAt)
        return true
    }

    /// Adds the end line `line`, ending its session, or returns false if it doesn't read.
    private mutating func addEnd(_ line: Data, using decoder: JSONDecoder) -> Bool {
        guard let end = try? decoder.decode(ResultsEnd.self, from: line),
              let session = sessionIndex(end.session)
        else { return false }
        sessions[session].end = end
        return true
    }

    /// Adds the header `line`, starting a session, or returns false if it doesn't read. One a newer SwiftMutator wrote
    /// refuses the file.
    private mutating func addHeader(_ line: Data, path: String, using decoder: JSONDecoder) throws -> Bool {
        if let version = try? decoder.decode(FormatVersion.self, from: line).formatVersion,
           version > ResultsCoding.newestFormatVersion {
            throw ResultsFileError.newerFormat(path: path, version: version)
        }
        guard var header = try? decoder.decode(ResultsHeader.self, from: line) else { return false }
        // A tree recorded as what changed since an earlier session's is made again from that one. A header whose tree
        // can't be doesn't read, and nor do its session's lines, whose results are then tested again.
        if let delta = header.projectDelta {
            let base = sessions.lazy.reversed().compactMap(\.header.project).first {
                $0.treeSHA256 == delta.baseTreeSHA256
            }
            guard let tree = base?.applying(delta) else { return false }
            header.project = tree
        }
        sessions.append(Session(header: header))
        return true
    }

    /// Where a session of results combined from several files (`combining(_:)`) was recorded: the index of its file,
    /// and its number there.
    struct SessionOrigin: Equatable {
        let file: Int
        let session: Int
    }

    /// The sessions and results of `files`, results files whose keys are all different, such as the shards of one
    /// split, as one file's: each file's sessions in turn, numbered from 1 across the files, and every result, under
    /// its session's new number. With the origin of each new number. Only what a reuse reads is combined: the control
    /// runs and the property, survivor and example reruns are a file's own, which a reuse doesn't keep.
    static func combining(_ files: [Self]) -> (recorded: Self, origins: [Int: SessionOrigin]) {
        var combined = Self()
        var origins: [Int: SessionOrigin] = [:]
        for (fileIndex, file) in files.enumerated() {
            // A results line belongs to the latest session with its number (`sessionIndex`), so a number a file
            // repeats maps to its last session.
            var renumbered: [Int: Int] = [:]
            for session in file.sessions {
                var moved = session
                moved.header.session = combined.sessions.count + 1
                renumbered[session.header.session] = moved.header.session
                origins[moved.header.session] = SessionOrigin(file: fileIndex, session: session.header.session)
                combined.sessions.append(moved)
            }
            for (key, result) in file.latest {
                var moved = result
                moved.session = renumbered[result.session] ?? result.session
                combined.latest[key] = moved
            }
        }
        return (combined, origins)
    }

    /// The latest session an earlier header started with `number`.
    private func sessionIndex(_ number: Int) -> Int? {
        sessions.lastIndex { $0.header.session == number }
    }

    private struct FormatVersion: Decodable {
        let formatVersion: Int
    }
}
