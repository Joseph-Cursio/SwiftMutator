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

    /// The project files of the projects that `containers`, workspaces and projects, open, and of those that these open
    /// in turn, at any depth, whether or not git ignores them. One outside the project and its copy isn't read, unless
    /// the test command opens it itself or by its own workspace, and nor are those it opens.
    static func projectFiles(
        openedBy containers: [(isWorkspace: Bool, path: FilePath)],
        in roots: ContainerRoots
    ) -> [URL] {
        // Where xcodebuild reads each, as `XcodeTargetSources.whereXcodeReads(_:in:)` says.
        let openedItself = containers.flatMap { container in
            let path = roots.whereToRead(container.path)
            return container.isWorkspace
                ? OutsideProjectCode.projects(owningWorkspaceAt: path)
                : [path.canonicalPath]
        }
        let named = containers.filter(\.isWorkspace).flatMap { workspace in
            OutsideProjectCode.projects(namedByWorkspaceAt: roots.whereToRead(workspace.path))
        }
        var toRead = openedItself + named.map(XcodeTargetSources.withItsFolderResolved)
        var read: Set<FilePath> = []
        var files: [URL] = []
        while let project = toRead.popLast() {
            let place = roots.whereToRead(project)
            guard read.insert(place).inserted else { continue }
            let file = URL(fileURLWithPath: place).appendingPathComponent("project.pbxproj")
            guard roots.contain(place) || openedItself.contains(project),
                  let text = try? String(contentsOf: file, encoding: .utf8)
            else {
                continue
            }
            files.append(file)
            let buildFile = XcodeBuildConditions.BuildFile(name: "project.pbxproj", text: text, path: file.path)
            let opened = ProjectFile(buildFile, takingVariablesAsWritten: true)?.projectsOpened ?? []
            toRead += opened.map(XcodeTargetSources.withItsFolderResolved)
        }
        return files.sorted { $0.path < $1.path }
    }

    /// Where the workspaces and projects that the test command opens are read.
    struct ContainerRoots {
        let project: URL
        /// The project or its copy, where the tests are built.
        let built: URL
        /// Where those that `listed` doesn't have are read: `built`, or `project`.
        let unlisted: URL
        /// The project's listed files, by their paths relative to it.
        let listed: Set<String>

        /// Where to read the workspace or project at `path`: one in the project or its copy may be read in the other.
        func whereToRead(_ path: FilePath) -> FilePath {
            guard unlisted != built, let relative = relativePath(of: path) else { return path }
            let place = built.appendingPathComponent(relative).path
            return isListed(relative) || isListedByALink(relative, at: place)
                ? place
                : unlisted.appendingPathComponent(relative).path
        }

        private func isListed(_ relative: String) -> Bool {
            ["project.pbxproj", "contents.xcworkspacedata"].contains { listed.contains(relative + "/" + $0) }
        }

        /// Whether `relative` is a link that is listed, or is below one: git lists a link by its own path, and nothing
        /// that it leads to. One that leads to a workspace or project in the project is as listed as that is.
        private func isListedByALink(_ relative: String, at place: FilePath) -> Bool {
            let parts = relative.split(separator: "/")
            guard parts.indices.contains(where: { listed.contains(parts[...$0].joined(separator: "/")) }) else {
                return false
            }
            guard let target = relativePath(of: LinksOnDisk.destination(ofLinkAt: place)) else { return true }
            return target == relative || isListed(target)
        }

        func contain(_ path: FilePath) -> Bool {
            relativePath(of: path) != nil
        }

        private func relativePath(of path: FilePath) -> String? {
            [built, project].lazy.compactMap { pathInProject(of: URL(fileURLWithPath: path), at: $0) }.first
        }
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
    /// A file reference or a folder synced with a group, and where it is.
    private struct OpenedPlace {
        let place: LocalPackageDependencies.PackagePath
        let isAReference: Bool
        let hasAnExplicitType: Bool
    }

    /// Whether the folder the project's paths start from is given by an absolute path.
    var startsFromAnAbsolutePath: Bool {
        let folder = objects[rootObjectID]?["projectDirPath"] as? String ?? ""
        return folder.expandingTildeInPath.hasPrefix("/")
    }

    /// The packages the project opens as folders, as `xcodebuild -list` was seen to: those its file references lead to
    /// (`packagesReferencedAsFolders`), and those below a folder synced with a group. Only what the project's object
    /// leads to counts, by its groups or its targets, as Xcode reads nothing else. Xcode opens some of those named by a
    /// link and not others, by the folder it runs in (`XcodeTargetSources.isALink`), so each counts: one too many only
    /// tests mutants again.
    var packageFolders: [LocalPackageDependencies.PackagePath] {
        packagesReferencedAsFolders + placesOpened.filter { !$0.isAReference }.flatMap { opened in
            XcodeTargetSources.packages(below: opened.place.path, withLinks: true)
                .map { .init(path: $0, isAbsolute: opened.place.isAbsolute, stepsOut: 0) }
        }
    }

    /// The packages whose folders the project's file references lead to, whatever type a reference has, unless that is
    /// an explicit one.
    var packagesReferencedAsFolders: [LocalPackageDependencies.PackagePath] {
        placesOpened
            .filter { $0.isAReference && !$0.hasAnExplicitType }
            .map(\.place)
            .filter { FileManager.default.fileExists(atPath: $0.path + "/Package.swift") }
    }

    /// The projects the project opens, as `xcodebuild -list` was seen to: one that a file reference leads to, whatever
    /// type the reference has, and those below a folder synced with a group.
    var projectsOpened: [FilePath] {
        placesOpened.flatMap { opened in
            opened.isAReference
                ? [opened.place.path].filter { $0.hasSuffix(".xcodeproj") }
                : XcodeTargetSources.projects(below: opened.place.path)
        }
    }

    /// The file references and the folders synced with a group that the project's object leads to.
    private var placesOpened: [OpenedPlace] {
        let used = usedObjects
        var groups: [String: String] = [:]
        for id in used.sorted() {
            for child in objects[id]?["children"] as? [String] ?? [] where groups[child] == nil {
                groups[child] = id
            }
        }
        return used.compactMap { id in
            let object = objects[id] ?? [:]
            let isAReference = object["isa"] as? String == "PBXFileReference"
            guard isAReference || object["isa"] as? String == "PBXFileSystemSynchronizedRootGroup",
                  let place = place(of: id, in: groups)
            else {
                return nil
            }
            return OpenedPlace(
                place: place,
                isAReference: isAReference,
                hasAnExplicitType: object["explicitFileType"] != nil
            )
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
