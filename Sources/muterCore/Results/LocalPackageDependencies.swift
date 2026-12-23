import Foundation

/// Asks which local packages the package in a folder depends on as it is built, by their folders with links resolved:
/// a manifest may name one in a branch that isn't taken, and only one of a package's manifests is used. Nil when that
/// can't be told (`SwiftPackageSources.localPackagesInUse`).
typealias LocalPackagesInUse = @Sendable (_ folder: URL) async -> Set<FilePath>?

/// The local packages a project builds from outside its own folder: those its package manifests name with
/// `.package(path:)`, and its Xcode projects with a local package reference, each by a literal path, and those theirs
/// name in turn. SwiftMutator copies only the project, beside it, so a relative path names the same folder from the
/// project and its copy, and every session builds whatever that folder holds then. A path a manifest computes, and any
/// other file outside the project that a build or a test reads, isn't found.
///
/// The paths are read from a manifest's text, which doesn't say which of them are in effect. So SwiftPM is asked, but
/// only of a package whose text names a folder outside the project, as most don't. When it can't tell, every folder
/// named counts: one too many only tests mutants again, while one too few could keep a result that no longer holds.
enum LocalPackageDependencies {
    struct Dependency: Equatable {
        /// The package's folder, absolute and standardized.
        let url: URL
        /// Its path relative to the project, which starts with `../`.
        let relativePath: String
    }

    /// The local packages outside `projectRoot` that the manifests among `paths`, relative to it, depend on, directly
    /// or through each other, sorted by path, less those that `inUse` says a package doesn't use. The manifests are
    /// read in `builtRoot`, the project or its copy beside it, where the tests are built: a test plan's copy keeps the
    /// manifests the plan was made with. A package inside the project is listed with it, and a folder that holds the
    /// project, which also holds SwiftMutator's copy and logs, is left out, and so is one that holds no package, as one
    /// that isn't there.
    ///
    /// What a package reached through a link names is looked for from the link, as SwiftPM and Xcode do, so a package
    /// is followed from each path that leads to it, but listed once. The project's listing has a link in it by where
    /// it points, not by what is there, so one to a package outside is listed here, by the folder it points to. A link
    /// outside to a package in the project is listed too: the copy builds that one from the project.
    static func outside(
        _ projectRoot: URL,
        manifests paths: some Sequence<String>,
        readIn builtRoot: URL,
        inUse: LocalPackagesInUse
    ) async -> [Dependency] {
        let root = builtRoot.standardizedFileURL.pathComponents
        let bounds = ProjectBounds(roots: [projectRoot, builtRoot])
        var manifests = paths.filter(isManifest).map { Manifest(url: builtRoot.appendingPathComponent($0), within: []) }
        var found: [String: URL] = [:]
        var followed: Set<FilePath> = []
        // What `inUse` said of each folder asked about: a package with several manifests is asked about once.
        var answers: [URL: Set<FilePath>?] = [:]
        while let manifest = manifests.popLast() {
            let named = packageFolders(namedIn: manifest.url)
                .compactMap { bounds.package(at: $0.url) }
                .filter { package in
                    !followed.contains(package.url.path) && !manifest.within.contains(package.identity)
                        && !packageManifests(in: package.url).isEmpty
                }
            guard !named.isEmpty else { continue }
            var used: Set<FilePath>?
            // An Xcode project has no branches: it uses every package it references.
            if manifest.url.lastPathComponent != "project.pbxproj" {
                let package = manifest.url.deletingLastPathComponent().standardizedFileURL
                if let answer = answers[package] {
                    used = answer
                } else {
                    let canBeTold = !isReachedThroughALink(package, from: builtRoot) && !looksBeyondItsText(package)
                    used = canBeTold ? await inUse(package) : nil
                    answers[package] = .some(used)
                }
            }
            for package in named where used?.contains(package.url.path.canonicalPath) ?? true {
                if let place = package.listedAs {
                    // The same one whatever order they are read in.
                    let target = package.target.path
                    found[target] = found[target].map { $0.path < place.path ? $0 : place } ?? place
                }
                followed.insert(package.url.path)
                let within = manifest.within.union([package.identity])
                manifests += packageManifests(in: package.url).map { Manifest(url: $0, within: within) }
            }
        }
        return found.values
            .sorted { $0.path < $1.path }
            .map { Dependency(url: $0, relativePath: relativePath(of: $0.pathComponents, from: root)) }
    }

    /// A manifest to read, and the `identity` of each package that led to it, its own among them. One of these that it
    /// names isn't followed again: SwiftPM refuses such a circle, and through links each time round is a new path. It
    /// can be named in a branch that isn't taken, though, and the search doesn't come back to what was followed, so a
    /// package that only another way to it builds is missed.
    private struct Manifest {
        let url: URL
        let within: Set<String>
    }

    private struct NamedPackage {
        /// Its folder by the path it was named by, which what it names is relative to.
        let url: URL
        /// Its folder with links resolved.
        let target: URL
        /// The folder to list it by; nil when the project's own listing has it.
        let listedAs: URL?

        /// Its folder, and the name it is reached by, which is how SwiftPM tells local packages apart, in any case.
        var identity: String {
            "\(target.path)/\(url.lastPathComponent.lowercased())"
        }
    }

    /// Where the project and its copy are, by the paths they were given and with links resolved.
    private struct ProjectBounds {
        private let named: [[String]]
        private let resolved: [[String]]

        init(roots: [URL]) {
            named = roots.map { Self.named($0).pathComponents }
            resolved = roots.map { Self.resolved($0).pathComponents }
        }

        /// The package to follow in the folder `given`, by its name on disk: on a disk that ignores case, a manifest
        /// can name it in another. Nil when the folder holds the project, or is in it and not reached through a link:
        /// then the project's listing has its manifests.
        func package(at given: URL) -> NamedPackage? {
            let folder = Self.named(given)
            let target = Self.resolved(folder)
            let path = folder.pathComponents
            let targetPath = target.pathComponents
            let holdsTheProject = named.contains { $0.starts(with: path) }
                || resolved.contains { $0.starts(with: targetPath) }
            guard !holdsTheProject else { return nil }
            guard named.contains(where: { path.starts(with: $0) }) else {
                return NamedPackage(url: folder, target: target, listedAs: folder)
            }
            guard resolved.contains(where: { targetPath.starts(with: $0) }) else {
                return NamedPackage(url: folder, target: target, listedAs: target)
            }
            return path == targetPath ? nil : NamedPackage(url: folder, target: target, listedAs: nil)
        }

        private static func named(_ folder: URL) -> URL {
            URL(fileURLWithPath: folder.standardizedFileURL.path.inTheCaseOnDisk)
        }

        private static func resolved(_ folder: URL) -> URL {
            URL(fileURLWithPath: folder.path.canonicalPath).standardizedFileURL
        }
    }

    /// Whether a manifest of the package in `folder` looks at files, its repository or the folder it is evaluated in,
    /// as one that names a local package only if it's there. SwiftPM caches what a manifest gives by its path, text
    /// and environment, so the tests can be built with what it gave before such a thing changed, and it evaluates a
    /// dependency's in the tested package's folder: describe's answer may not be the one the tests are built with.
    private static func looksBeyondItsText(_ folder: URL) -> Bool {
        packageManifests(in: folder).contains { manifest in
            guard let text = try? String(contentsOf: manifest, encoding: .utf8) else { return true }
            return replacing(lineComment, in: text).range(of: outsideLook, options: .regularExpression) != nil
        }
    }

    /// Whether a link leads from `root` to the package in `folder`. SwiftPM builds what such a package names relative
    /// to the link, but describes it relative to where the link points, which can be another folder. A path in another
    /// case than the disk's isn't a link.
    private static func isReachedThroughALink(_ folder: URL, from root: URL) -> Bool {
        let path = relativePath(
            of: folder.path.inTheCaseOnDisk.pathComponents,
            from: root.standardizedFileURL.path.inTheCaseOnDisk.pathComponents
        )
        let resolved = relativePath(
            of: URL(fileURLWithPath: folder.path.canonicalPath).pathComponents,
            from: URL(fileURLWithPath: root.path.canonicalPath).pathComponents
        )
        return path != resolved
    }

    /// The folders inside `projectRoot` that the manifests among `paths`, relative to it, name by an absolute path,
    /// sorted by path. The copy's manifests name the same folders, in the project, so the copy builds them from there,
    /// unmutated, and its mutants in them are never built. Only the project's own manifests are read.
    static func namedByAbsolutePath(inside projectRoot: URL, manifests paths: some Sequence<String>) -> [URL] {
        let root = projectRoot.standardizedFileURL.pathComponents
        var found: [String: URL] = [:]
        for manifest in paths.filter(isManifest).map({ projectRoot.appendingPathComponent($0) }) {
            for (folder, isAbsolute) in packageFolders(namedIn: manifest) where isAbsolute {
                let components = folder.pathComponents
                if components.count > root.count, components.starts(with: root) {
                    found[folder.path] = folder
                }
            }
        }
        return found.values.sorted { $0.path < $1.path }
    }

    /// `Package.swift`, `Package@swift-*.swift`, or an Xcode project's `project.pbxproj`.
    static func isManifest(_ path: String) -> Bool {
        let components = path.split(separator: "/")
        guard let name = components.last else { return false }
        if name == "project.pbxproj" {
            return components.count >= 2 && components[components.count - 2].hasSuffix(".xcodeproj")
        }
        return name == "Package.swift" || name.hasPrefix("Package@swift-") && name.hasSuffix(".swift")
    }

    /// `components`' path from `root`'s, as `../` steps up and then down.
    static func relativePath(of components: [String], from root: [String]) -> String {
        let shared = zip(root, components).prefix { $0 == $1 }.count
        return (Array(repeating: "..", count: root.count - shared) + components.dropFirst(shared))
            .joined(separator: "/")
    }

    /// `.package(path: "…")`, and `.package(name: "…", path: "…")`.
    private static let packagePath = #"\.package\s*\(\s*(?:name\s*:\s*"[^"]*"\s*,\s*)?path\s*:\s*"((?:[^"\\]|\\.)*)""#
    /// An Xcode project's local package reference: `relativePath = ../Core;`, or quoted.
    private static let xcodeReference =
        #"isa\s*=\s*XCLocalSwiftPackageReference\s*;\s*relativePath\s*=\s*(?:"((?:[^"\\]|\\.)*)"|([^;\s]+))\s*;"#
    /// A block comment, or a line that is only a comment: a dependency commented out is no dependency.
    private static let comment = #"(?m)/\*[\s\S]*?\*/|^[ \t]*//.*$"#
    private static let lineComment = #"(?m)^[ \t]*//.*$"#
    /// What a manifest reads files, its repository, its working folder, the time or another program's output with.
    private static let outsideLook = #"\b(?:FileManager|FileHandle|InputStream|UserDefaults|gitInformation"#
        + #"|currentDirectoryPath|\w*contentsOf\w*|checkResource\w*|resourceValues"#
        + #"|(?:Process|Date|\w*open\w*|\w*stat|access|getcwd|readlink|realpath|system)\s*\()"#

    /// The folders the manifest at `manifest` names, standardized, and whether it names each by an absolute path: a
    /// package manifest's other paths are relative to its folder, and an Xcode project's to the folder that holds it.
    private static func packageFolders(namedIn manifest: URL) -> [(url: URL, isAbsolute: Bool)] {
        guard let text = try? String(contentsOf: manifest, encoding: .utf8) else { return [] }
        let isXcodeProject = manifest.lastPathComponent == "project.pbxproj"
        let base = isXcodeProject
            ? manifest.deletingLastPathComponent().deletingLastPathComponent()
            : manifest.deletingLastPathComponent()
        let paths = isXcodeProject
            ? captures(of: xcodeReference, in: text)
            : captures(of: packagePath, in: replacing(comment, in: text))
        return paths.map { path in
            let expanded = path.expandingTildeInPath
            let isAbsolute = expanded.hasPrefix("/")
            let folder = isAbsolute ? URL(fileURLWithPath: expanded) : base.appendingPathComponent(expanded)
            // `..` is taken off the text first, as SwiftPM and Xcode do: standardizedFileURL resolves every link in a
            // path that holds a `..`.
            let lexical = XcodeBuildConditions.lexicallyNormalized(folder.path)
            return (URL(fileURLWithPath: lexical).standardizedFileURL, isAbsolute)
        }
    }

    /// The local packages' folders the package manifests at the top of `folder` name with `.package(path:)`,
    /// standardized.
    static func localPackageFolders(namedBy folder: URL) -> [URL] {
        packageManifests(in: folder).flatMap(packageFolders(namedIn:)).map(\.url)
    }

    /// A package manifest at the top of `folder` that depends on a local package by a path that isn't a literal one,
    /// as `.package(path: root + "/Core")`, which `localPackageFolders(namedBy:)` can't follow; nil if none does.
    static func manifestWithAComputedPackagePath(in folder: URL) -> URL? {
        packageManifests(in: folder).first { manifest in
            guard let text = try? String(contentsOf: manifest, encoding: .utf8) else { return false }
            let code = replacing(comment, in: text)
            return captures(of: anyPackagePath, in: code).count > captures(of: packagePath, in: code).count
        }
    }

    /// A `.package(…)` call that passes a `path:`, whatever its value.
    private static let anyPackagePath = #"(\.package\s*\([^()]*?\bpath\s*:)"#

    /// The package manifests at the top of `folder`.
    private static func packageManifests(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter(isManifest).sorted().map { folder.appendingPathComponent($0) }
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

    private static func replacing(_ pattern: String, in text: String) -> String {
        NSRegularExpression.regexWithPattern(pattern)
            .stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
    }
}
