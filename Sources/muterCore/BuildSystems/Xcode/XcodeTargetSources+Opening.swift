import Foundation

extension XcodeTargetSources {
    /// The workspace or project the test command with `arguments`, run at `root`, opens: the one it names, or else, as
    /// xcodebuild picks, the one project at the top of the folder, or else the one workspace. Nil when neither tells.
    static func container(
        openedAt root: FilePath,
        arguments: [String],
        fileManager: FileSystemManager
    ) -> (isWorkspace: Bool, path: FilePath)? {
        if let named = container(namedIn: arguments, at: root) {
            return named
        }
        let topLevel = (try? fileManager.contentsOfDirectory(atPath: root)) ?? []
        let projects = topLevel.filter { $0.hasSuffix(".xcodeproj") }
        let workspaces = topLevel.filter { $0.hasSuffix(".xcworkspace") }
        if projects.count == 1 {
            return (false, root + "/" + projects[0])
        }
        return projects.isEmpty && workspaces.count == 1 ? (true, root + "/" + workspaces[0]) : nil
    }

    /// The workspace or project that `arguments` name with `-workspace` or `-project`, relative to `root`.
    static func container(
        namedIn arguments: [String],
        at root: FilePath
    ) -> (isWorkspace: Bool, path: FilePath)? {
        let given = XcodebuildArguments(arguments).arguments.last { argument in
            argument.kind == .option && ["-workspace", "-project"].contains(argument.name) && argument.written.count > 1
        }
        return given.map { given in
            let path = given.written[1]
            return (given.name == "-workspace", path.hasPrefix("/") ? path : root + "/" + path)
        }
    }

    /// The projects, and local packages, the test command opens: those a workspace names, or the one project.
    static func openedProjects(
        inProjectAt root: FilePath,
        arguments: [String],
        fileManager: FileSystemManager
    ) -> Result<Opened, Failure> {
        guard let container = container(openedAt: root, arguments: arguments, fileManager: fileManager) else {
            return .failure(Failure(reason: "it can't tell which project or workspace the test command opens"))
        }
        guard container.isWorkspace else {
            return .success(Opened(container: container, projects: [container.path]))
        }
        // A project's own workspace opens that project, and a package's in `.swiftpm/xcode`, that package.
        let parent = container.path.deletingLastPathComponent
        if parent.hasSuffix(".xcodeproj") {
            return .success(Opened(container: (false, parent), projects: [parent]))
        }
        if container.path.hasSuffix("/.swiftpm/xcode/package.xcworkspace") {
            // Without the `.` of `./.swiftpm`, as every other package's path is.
            let package = parent.deletingLastPathComponent.deletingLastPathComponent
            return .success(
                Opened(container: container, packages: [XcodeBuildConditions.lexicallyNormalized(package)])
            )
        }

        // xcodebuild resolves the links in the workspace's own path first, so a location's `..` goes from there.
        let contents = container.path.canonicalPath + "/contents.xcworkspacedata"
        let workspace = (try? String(contentsOfFile: contents, encoding: .utf8)).map { text in
            XcodeBuildConditions.BuildFile(name: "contents.xcworkspacedata", text: text, path: contents)
        }
        // A location's `..` is taken off before its links are followed, as xcodebuild does.
        let named = workspace.flatMap(XcodeBuildConditions.locations(inWorkspace:))
        guard let locations = named?.map(XcodeBuildConditions.lexicallyNormalized) else {
            return .failure(Failure(reason: "it can't read \(relative(container.path, to: root))"))
        }
        if let nested = locations.first(where: { $0.hasSuffix(".xcworkspace") }) {
            return .failure(Failure(reason: "the workspace names another workspace, \(relative(nested, to: root))"))
        }
        let projects = locations.filter { $0.hasSuffix(".xcodeproj") }
        let packages = locations.filter { fileManager.fileExists(atPath: $0 + "/Package.swift") && !isALink($0) }
        guard !projects.isEmpty || !packages.isEmpty else {
            return .failure(Failure(reason: "\(relative(container.path, to: root)) names no project or package"))
        }
        return .success(Opened(container: container, projects: projects, packages: packages))
    }

    /// The local packages at any depth below `folder`, one synced with a project's group, which Xcode opens as it does
    /// a package a folder reference names. Not one that is the folder itself, or is inside another package, as Xcode
    /// 27.3 was seen to do. With those that a link there leads to when `withLinks`, though not what is below a linked
    /// folder, which Xcode doesn't look in.
    static func packages(below folder: FilePath, withLinks: Bool = false) -> [FilePath] {
        // On Linux, the enumerator finds nothing in a folder that is itself a link.
        guard let paths = FileManager.default.enumerator(atPath: folder.canonicalPath) else { return [] }
        var packages: [FilePath] = []
        while let path = paths.nextObject() as? FilePath {
            // The type of every file takes long to read in a big folder.
            guard FileManager.default.fileExists(atPath: "\(folder)/\(path)/Package.swift") else { continue }
            let isAFolder = paths.fileAttributes?[.type] as? FileAttributeType == .typeDirectory
            if isAFolder || withLinks {
                packages.append(folder + "/" + path)
            }
            if isAFolder {
                paths.skipDescendants()
            }
        }
        return packages
    }

    /// The Xcode projects at any depth below `folder`, one synced with a project's group, which Xcode opens as it does
    /// a project a file reference names.
    static func projects(below folder: FilePath) -> [FilePath] {
        // On Linux, the enumerator finds nothing in a folder that is itself a link.
        guard let paths = FileManager.default.enumerator(atPath: folder.canonicalPath) else { return [] }
        var projects: [FilePath] = []
        while let path = paths.nextObject() as? FilePath {
            guard path.hasSuffix(".xcodeproj") else { continue }
            projects.append(folder + "/" + path)
            // On Darwin, skipping the descendants of anything but a folder skips the next folder.
            if paths.fileAttributes?[.type] as? FileAttributeType == .typeDirectory {
                paths.skipDescendants()
            }
        }
        return projects
    }

    /// Whether the last part of `path` is a symbolic link. Xcode 27.3 was seen to open a package by a workspace entry,
    /// or a project's folder reference, that is itself a link to it only when the link's destination, taken from the
    /// folder xcodebuild runs in and not from the link's, is a folder; a link above it is fine. Those it does open
    /// aren't told apart here, but `LocalPackageDependencies` counts them all.
    static func isALink(_ path: FilePath) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil
    }

    /// Where xcodebuild reads the project at `project` from, which the paths in its project file go from. When the
    /// test command opens it itself, with `-project`, its own workspace, or as the one project in the folder, where
    /// its links lead. When a workspace or another project names it, its path with `..` taken off first, then its
    /// folder's links resolved, so that a project file that is itself a link is read beside the link.
    static func whereXcodeReads(_ project: FilePath, in opened: Opened) -> FilePath {
        if !opened.container.isWorkspace, project == opened.container.path {
            return project.canonicalPath
        }
        return withItsFolderResolved(project)
    }
}
