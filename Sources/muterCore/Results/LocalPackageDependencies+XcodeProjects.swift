import Foundation

extension LocalPackageDependencies {
    /// An Xcode project's local package reference: `relativePath = ../Core;`, or quoted.
    private static let xcodeReference =
        #"isa\s*=\s*XCLocalSwiftPackageReference\s*;\s*relativePath\s*=\s*(?:"((?:[^"\\]|\\.)*)"|([^;\s]+))\s*;"#

    /// The paths of the packages that the project file at `path`, which holds `text`, opens: those it has a local
    /// package reference to, and those it has as a folder (`ProjectFile.packageFolders`). Of a file that can't be
    /// parsed, the first alone.
    static func packagePaths(namedInProjectFile text: String, at path: FilePath) -> [PackagePath] {
        let file = XcodeBuildConditions.BuildFile(name: path.lastPathComponent, text: text, path: path)
        guard let project = ProjectFile(file, takingVariablesAsWritten: true) else {
            let base = path.deletingLastPathComponent.deletingLastPathComponent
            return captures(of: xcodeReference, in: text).map { packagePath($0, from: base) }
        }
        let references = project.objects.values
            .filter { $0["isa"] as? String == "XCLocalSwiftPackageReference" }
            .compactMap { $0["relativePath"] as? String }
            .map { packagePath($0, from: project.sourceRoot, isAbsolute: project.startsFromAnAbsolutePath) }
        return (references + project.packageFolders).sorted { $0.path < $1.path }
    }

    /// The first group of `pattern` that took part in each match in `text`, unescaped.
    private static func captures(of pattern: String, in text: String) -> [String] {
        let expression = NSRegularExpression.regexWithPattern(pattern)
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            (1..<match.numberOfRanges)
                .lazy
                .compactMap { Range(match.range(at: $0), in: text) }
                .first
                .map { unescaped(String(text[$0])) }
        }
    }

    /// A quoted string's contents, with each `\"` and `\\` unescaped.
    private static func unescaped(_ quoted: String) -> String {
        quoted.replacingOccurrences(of: #"\""#, with: "\"").replacingOccurrences(of: #"\\"#, with: #"\"#)
    }
}

extension ProjectFile {
    /// Whether the folder the project's paths start from is given by an absolute path.
    var startsFromAnAbsolutePath: Bool {
        let folder = objects[rootObjectID]?["projectDirPath"] as? String ?? ""
        return folder.expandingTildeInPath.hasPrefix("/")
    }

    /// The packages the project opens as folders, as `xcodebuild -list` was seen to: one that a file reference leads
    /// to, whatever type the reference has, unless that is an explicit one, and those below a folder synced with a
    /// group. Only what the project's object leads to counts, by its groups or its targets, as Xcode reads nothing
    /// else. Xcode opens some of those named by a link and not others, by the folder it runs in
    /// (`XcodeTargetSources.isALink`), so each counts: one too many only tests mutants again.
    var packageFolders: [LocalPackageDependencies.PackagePath] {
        let used = usedObjects
        var groups: [String: String] = [:]
        for id in used.sorted() {
            for child in objects[id]?["children"] as? [String] ?? [] where groups[child] == nil {
                groups[child] = id
            }
        }
        return used.flatMap { id -> [LocalPackageDependencies.PackagePath] in
            let object = objects[id] ?? [:]
            let isAReference = object["isa"] as? String == "PBXFileReference" && object["explicitFileType"] == nil
            guard isAReference || object["isa"] as? String == "PBXFileSystemSynchronizedRootGroup",
                  let place = place(of: id, in: groups)
            else {
                return []
            }
            guard isAReference else {
                return XcodeTargetSources.packages(below: place.path, withLinks: true)
                    .map { .init(path: $0, isAbsolute: place.isAbsolute, stepsOut: 0) }
            }
            return FileManager.default.fileExists(atPath: place.path + "/Package.swift") ? [place] : []
        }
    }

    /// The IDs of the objects that the project's leads to.
    private var usedObjects: Set<String> {
        var used: Set<String> = []
        var next = [rootObjectID]
        while let id = next.popLast() {
            guard let object = objects[id], used.insert(id).inserted else { continue }
            next += Self.strings(in: object)
        }
        return used
    }

    /// Every string in `value`, an object of a project file or a value in one: any may be another object's ID.
    private static func strings(in value: Any) -> [String] {
        switch value {
        case let string as String: [string]
        case let array as [Any]: array.flatMap(strings(in:))
        case let dictionary as [String: Any]: dictionary.values.flatMap(strings(in:))
        default: []
        }
    }

    /// Where xcodebuild looks for the folder of the file reference or synced folder `id`; nil when it doesn't. `groups`
    /// has the group each object is in. One in none starts from the project's folder, as does a group whose source tree
    /// Xcode doesn't know. A variable is taken as it is written, unlike in a build, and the name of a file reference
    /// without a path is its path.
    private func place(of id: String, in groups: [String: String]) -> LocalPackageDependencies.PackagePath? {
        var (current, visited, path) = (id, Set<String>(), "")
        // A project file is a tree, but one that Xcode didn't write may not be.
        while visited.insert(current).inserted, let object = objects[current] {
            let isAFile = object["isa"] as? String == "PBXFileReference"
            let named = (object["path"] as? String ?? (isAFile ? object["name"] as? String : nil) ?? "")
                .expandingTildeInPath
            let place = named + "/" + path
            guard !named.hasPrefix("/") else { return packagePath(place, isAbsolute: true) }
            switch object["sourceTree"] as? String {
            case "<group>":
                path = place
                guard let group = groups[current] else { return packagePath(path) }
                current = group

            case "SOURCE_ROOT", "<absolute>":
                return packagePath(place)

            default:
                return object["children"] == nil ? nil : packagePath(path)
            }
        }
        return nil
    }

    /// `path`, from the project's folder unless `isAbsolute`.
    private func packagePath(_ path: FilePath, isAbsolute: Bool = false) -> LocalPackageDependencies.PackagePath {
        .init(
            path: XcodeBuildConditions.lexicallyNormalized(isAbsolute ? path : sourceRoot + "/" + path),
            isAbsolute: isAbsolute || startsFromAnAbsolutePath,
            stepsOut: 0
        )
    }
}
