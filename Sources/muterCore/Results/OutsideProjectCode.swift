import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// A path a workspace references, absolute and standardized, and whether the workspace names it by an absolute path,
/// which the copy's workspace names too.
private struct WorkspaceReference {
    let url: URL
    let isAbsolute: Bool
}

/// Reads a workspace's `FileRef` locations, resolving each against the `Group`s it is in, as xcodebuild was seen to.
private final class WorkspaceReader: NSObject, XMLParserDelegate {
    private let container: WorkspaceReference
    /// Where each group the parser is in is, innermost last.
    private var groups: [WorkspaceReference] = []
    private(set) var references: [WorkspaceReference] = []

    init(container: URL) {
        self.container = WorkspaceReference(url: container.standardizedFileURL, isAbsolute: false)
    }

    func parser(
        _: XMLParser,
        didStartElement elementName: String,
        namespaceURI _: String?,
        qualifiedName _: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        switch elementName {
        case "Group":
            groups.append(folder(ofGroupAt: attributeDict["location"] ?? ""))

        case "FileRef":
            if let location = attributeDict["location"], let reference = resolve(location) {
                references.append(reference)
            }

        default:
            break
        }
    }

    func parser(
        _: XMLParser,
        didEndElement elementName: String,
        namespaceURI _: String?,
        qualifiedName _: String?
    ) {
        if elementName == "Group", !groups.isEmpty {
            groups.removeLast()
        }
    }

    /// Where the references in a group with `location` start from: its folder, or the container, whatever group it is
    /// in, when it has no location, one that names no folder, as any `self:` one, or one where there is nothing.
    private func folder(ofGroupAt location: String) -> WorkspaceReference {
        guard !location.hasPrefix("self:"), let folder = resolve(location),
              FileManager.default.fileExists(atPath: folder.url.path)
        else {
            return container
        }
        return folder
    }

    /// Where `location` is; nil if it names nothing that is opened.
    private func resolve(_ location: String) -> WorkspaceReference? {
        guard let colon = location.firstIndex(of: ":") else { return nil }
        let path = String(location[location.index(after: colon)...]).expandingTildeInPath
        let kind = location[..<colon]
        if path.hasPrefix("/"), ["group", "container", "absolute", "self", "developer"].contains(kind) {
            return WorkspaceReference(url: LocalPackageDependencies.folder(at: path), isAbsolute: true)
        }
        let base: WorkspaceReference
        switch kind {
        case "group":
            base = groups.last ?? container

        case "container", "absolute":
            base = container

        default:
            return nil
        }
        return path.isEmpty
            ? base
            : WorkspaceReference(
                url: LocalPackageDependencies.folder(at: base.url.path + "/" + path),
                isAbsolute: base.isAbsolute
            )
    }
}

/// The code outside the project's folder that its build uses from where it is. SwiftMutator copies only the project,
/// beside it, so a relative path names the same folder from the project and its copy, and that code is built as it is,
/// unmutated. It is the local packages the project's manifests name and use (`LocalPackageDependencies`), and the Xcode
/// projects and packages its workspaces reference outside it. A run says what it found once, before anything is
/// built, as a notice: such a project builds and tests as it would anyway, only without mutants in that code.
///
/// An absolute path names the same folder from the copy too, so code inside the project that a workspace or manifest
/// names by one is also built from the project, unmutated. That is worse: its mutants are made in the copy, but never
/// built, so they survive. A run warns of it, also once.
enum OutsideProjectCode {
    /// The paths relative to `projectRoot`, which start with `../`, of `localPackages`, and of the Xcode projects and
    /// packages outside it that the workspaces among `paths`, relative to it, reference, sorted. One that a link gives
    /// two paths is there once, by the path a local package goes by.
    static func paths(
        in projectRoot: URL,
        listed paths: some Sequence<String>,
        localPackages: [LocalPackageDependencies.Dependency]
    ) -> [String] {
        let references = workspaceReferences(outside: projectRoot, workspaces: paths)
        let named = (localPackages + references).map { ($0.url.path.canonicalPath, $0.relativePath) }
        return Dictionary(named) { first, _ in first }.values.sorted()
    }

    /// The Xcode projects and package folders inside `projectRoot` that the workspaces and manifests among `paths`,
    /// relative to it, name by an absolute path, through a link outside it too, by their paths relative to it, without
    /// duplicates and sorted.
    static func namedByAbsolutePath(in projectRoot: URL, listed paths: some Sequence<String>) -> [String] {
        let pathList = Array(paths)
        let packages = LocalPackageDependencies.namedByAbsolutePath(inside: projectRoot, manifests: pathList)
        let references = builtReferences(in: projectRoot, workspaces: pathList)
            .filter(\.isAbsolute)
            .compactMap { LocalPackageDependencies.pathInProject(of: $0.url, at: projectRoot) }
        return Set(packages + references).sorted()
    }

    /// The Xcode projects and package folders outside `projectRoot` that the workspaces among `paths`, relative to it,
    /// reference, sorted by path. As for local packages, one inside the project is left to `namedByAbsolutePath`, and
    /// a folder that holds the project, which also holds SwiftMutator's copy and logs, is left out. The other projects
    /// these reference are not read in turn.
    static func workspaceReferences(
        outside projectRoot: URL,
        workspaces paths: some Sequence<String>
    ) -> [LocalPackageDependencies.Dependency] {
        let root = projectRoot.standardizedFileURL.pathComponents
        let resolvedRoot = projectRoot.path.canonicalPath.pathComponents
        var found: [String: URL] = [:]
        for reference in builtReferences(in: projectRoot, workspaces: paths) {
            let components = reference.url.pathComponents
            let holdsTheProject = root.starts(with: components)
                || resolvedRoot.starts(with: reference.url.path.canonicalPath.pathComponents)
            guard !components.starts(with: root), !holdsTheProject else { continue }
            found[reference.url.path] = reference.url
        }
        return found.values.sorted { $0.path < $1.path }.map {
            .init(url: $0, relativePath: LocalPackageDependencies.relativePath(of: $0.pathComponents, from: root))
        }
    }

    /// A workspace's `contents.xcworkspacedata`, but not that of the workspace inside an Xcode project
    /// (`project.xcworkspace`), which only references the project itself.
    static func isWorkspace(_ path: String) -> Bool {
        let components = path.split(separator: "/")
        return components.count >= 2
            && components[components.count - 1] == "contents.xcworkspacedata"
            && components[components.count - 2].hasSuffix(".xcworkspace")
            && !components.dropLast(2).contains { $0.hasSuffix(".xcodeproj") }
    }

    /// The folders of the packages that the workspace at `workspace` opens, in the project or outside it, and whether
    /// it names each by an absolute path. xcodebuild resolves the links in the workspace's own path first.
    static func packages(openedByWorkspaceAt workspace: FilePath) -> [(url: URL, isAbsolute: Bool)] {
        references(in: URL(fileURLWithPath: workspace.canonicalPath + "/contents.xcworkspacedata"))
            .filter { $0.url.pathExtension != "xcodeproj" && isBuilt($0.url) }
            .map { ($0.url, $0.isAbsolute) }
    }

    /// The project whose own workspace the one at `workspace` is, which it opens, though its file names it by none of
    /// the locations read here; none for a workspace that isn't in a project. The workspace may not be on disk, as
    /// Xcode makes one, or be a link to another project's, which is the one opened then: both count.
    static func projects(owningWorkspaceAt workspace: FilePath) -> [FilePath] {
        [workspace.deletingLastPathComponent.canonicalPath, workspace.canonicalPath.deletingLastPathComponent]
            .filter { $0.hasSuffix(".xcodeproj") }
    }

    /// The Xcode projects that the workspace at `workspace` names, in the project or outside it.
    static func projects(namedByWorkspaceAt workspace: FilePath) -> [FilePath] {
        references(in: URL(fileURLWithPath: workspace.canonicalPath + "/contents.xcworkspacedata"))
            .map(\.url)
            .filter { $0.pathExtension == "xcodeproj" }
            .map(\.path)
    }

    /// What the workspaces among `paths`, relative to `projectRoot`, reference that is built: a file, or a folder that
    /// is neither an Xcode project nor a package, isn't, and nor is anything that doesn't exist. A package named by a
    /// path that is itself a link is, as Xcode opens some of those (`XcodeTargetSources.isALink`).
    private static func builtReferences(
        in projectRoot: URL,
        workspaces paths: some Sequence<String>
    ) -> [WorkspaceReference] {
        paths.filter(isWorkspace).flatMap { path in
            references(in: projectRoot.appendingPathComponent(path)).filter { isBuilt($0.url) }
        }
    }

    /// What the workspace file at `file` references. A `group:` location is relative to the group it is in, and a
    /// top-level one, as a `container:` or a relative `absolute:` location, to the folder that holds the workspace. An
    /// absolute path, or one from `~`, is a path of its own after any kind, and so is a `group:` location in a group
    /// with one. A relative path after another kind, as `self:` or `developer:`, names nothing of the project's.
    private static func references(in file: URL) -> [WorkspaceReference] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        let reader = WorkspaceReader(container: file.deletingLastPathComponent().deletingLastPathComponent())
        let parser = XMLParser(data: data)
        parser.delegate = reader
        // A workspace that doesn't parse keeps what was read before the error.
        parser.parse()
        return reader.references
    }

    /// An Xcode project, or a folder that holds a package manifest.
    private static func isBuilt(_ url: URL) -> Bool {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue else {
            return false
        }
        if url.pathExtension == "xcodeproj" {
            return true
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        return names.contains(where: LocalPackageDependencies.isManifest)
    }
}
