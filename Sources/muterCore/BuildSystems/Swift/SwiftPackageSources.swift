import Foundation

/// The Swift files a SwiftPM package's targets compile, from `swift package describe`, in the targets its tests reach.
/// Discovery mutates only these: a file that no such target builds, such as an example app's or an unused target's,
/// gets mutants no test can kill, which count as survivors.
enum SwiftPackageSources {
    /// Why the files couldn't be listed.
    enum Failure: Error, Equatable {
        /// The test command, this executable, isn't `swift`, so it can't be asked to describe the package.
        case notSwift(String)
        /// The package the test command's `--package-path` names, as given, isn't in the project.
        case packageOutsideProject(String)
        /// The command, the test command's executable, couldn't be started.
        case couldNotRun(String)
        /// `swift package describe` of the package at this path failed, with the first line of its errors that says
        /// `error:`, or else its first.
        case describeFailed(packagePath: String, error: String)
        /// What `swift package describe` printed for the package at this path couldn't be read.
        case unreadableDescription(packagePath: String)
        /// There's no package at this path: SwiftPM looked in the folders above it and described another.
        case noPackage(packagePath: String)

        /// Why the files couldn't be listed, to follow "SwiftMutator couldn't tell which files the package's targets
        /// compile: ".
        var reason: String {
            switch self {
            case let .notSwift(command):
                return "the test command, \(command), isn't swift"

            case let .packageOutsideProject(path):
                return "the package the test command names, \(path), isn't in the project"

            case let .couldNotRun(command):
                return "\(command) couldn't be started"

            case let .describeFailed(path, error):
                let failed = "`swift package describe` failed for \(path)"
                return error.isEmpty ? failed : "\(failed): \(error)"

            case let .unreadableDescription(path):
                return "what `swift package describe` printed for \(path) couldn't be read"

            case let .noPackage(path):
                return "there's no Package.swift in \(path)"
            }
        }
    }

    /// The types of target that hold no code under test: a test target, which holds the tests, a plugin, which runs in
    /// the build, and a snippet.
    static let typesNotUnderTest: Set = ["test", "plugin", "snippet"]

    /// The options of the test command that `swift package describe` needs too: without `--disable-sandbox`, it can't
    /// compile the manifest where the tests can't use the sandbox either.
    private static let forwardedFlags: Set = ["--disable-sandbox"]
    /// The options with a value that `swift package describe` needs too: the flags the manifest is compiled with,
    /// which can add or take out targets in `#if` blocks.
    private static let forwardedOptionsWithValues = ["-Xmanifest", "-Xbuild-tools-swiftc"]

    /// A package in the project, as `swift package describe` gives it.
    struct Package: Equatable {
        /// The path `swift package` was given for it: `root`, or a folder in it.
        let path: FilePath
        /// Its targets of types under test.
        let targets: [PackageTarget]
        /// Its test targets.
        var testTargets: [PackageTarget] = []
        /// The targets of each of its products, by the product's name.
        var products: [String: [String]] = [:]
        /// The folders of the local packages outside the project that it depends on.
        var packagesOutside: [FilePath] = []
    }

    /// A target in a `Package`.
    struct PackageTarget: Equatable {
        /// nil only if describe didn't name it; a target's name is what ties it to its manifest's settings.
        let name: String?
        /// The Swift files it compiles, relative to the project at `root`.
        let files: [FilePath]
        /// Its type, such as `library`, `executable` or `test`.
        var type = "library"
        /// The targets of its own package that it depends on, by name, whatever their conditions.
        var targetDependencies: [String] = []
        /// The products of other packages that it depends on, by name, whatever their conditions.
        var productDependencies: [String] = []
    }

    /// The Swift files, relative to the project at `root`, that the tested package compiles, and those of the local
    /// packages in the project that it depends on, at any depth, in the targets its tests can reach
    /// (`reachedByTheTests(_:)`): every target's but those of `typesNotUnderTest`. The tested package is the one that
    /// the test command in `configuration` names with `--package-path`, relative to `root`, where the command runs, or
    /// else the one at `root`. A local package outside the project isn't copied with it, so its files aren't listed.
    /// Nor are the files that a link to a folder leads to outside the project: mutating them would change the files
    /// there. A file that links to folders give two paths is listed once, by its path without them. A link to a file is
    /// listed by its own path, as the mutated file replaces the link in the copy.
    static func files(
        inProjectAt root: FilePath,
        testedBy configuration: MuterConfiguration,
        process: ProcessFactory
    ) async -> Result<[FilePath], Failure> {
        await packages(inProjectAt: root, testedBy: configuration, process: process).map { packages in
            Set(reachedByTheTests(packages).flatMap(\.files)).sorted()
        }
    }

    /// The tested package and the local packages in the project that it depends on, at any depth, as `files` describes
    /// them; without `followingDependencies`, the tested package alone.
    static func packages(
        inProjectAt root: FilePath,
        testedBy configuration: MuterConfiguration,
        process: ProcessFactory,
        followingDependencies: Bool = true
    ) async -> Result<[Package], Failure> {
        let swift = configuration.testCommandExecutable
        guard swift.lastPathComponent == "swift" else {
            return .failure(.notSwift(swift))
        }
        // describe resolves the links in a package's own path, but not those in its local dependencies' paths, so
        // every path is compared with its links resolved.
        let canonicalRoot = root.canonicalPath
        // Relative to `root`, which is "".
        var testedPackage: FilePath = ""
        if let tested = packagePath(in: configuration.testCommandArguments) {
            guard let inProject = projectPath(of: tested, in: root, canonicalRoot: canonicalRoot) else {
                return .failure(.packageOutsideProject(tested))
            }
            testedPackage = inProject
        }
        let options = forwardedOptions(in: configuration.testCommandArguments)

        var packages: [Package] = []
        // Each package's dependencies, by its folder in the project: one that a link gives two paths is described once.
        var dependencies: [FilePath: [FilePath]] = [:]
        // The paths followed, and, with each to follow, the packages that led to it: through links, each time round a
        // circle is a new path.
        var followed: Set<FilePath> = []
        var toFollow = [(path: testedPackage.isEmpty ? root : root + "/" + testedPackage, within: Set<String>())]
        while let (reached, within) = toFollow.popLast() {
            // The package at `root`, too, when the tested one is in a folder of the project and depends on it.
            let identity = FollowedPackages.identity(of: reached)
            guard let folder = projectPath(of: reached, in: root, canonicalRoot: canonicalRoot),
                  !within.contains(identity), followed.insert(reached).inserted
            else {
                continue
            }
            if dependencies[folder] == nil {
                let path = folder.isEmpty ? root : root + "/" + folder
                switch await describe(path, with: swift, options: options, process: process) {
                case let .success(description):
                    dependencies[folder] = description.dependencies.compactMap(\.path)
                    var described = package(
                        at: path,
                        inFolder: folder,
                        describedAs: description,
                        in: root,
                        canonicalRoot: canonicalRoot
                    )
                    described.packagesOutside = builtPaths(of: dependencies[folder] ?? [], reachedFrom: reached)
                        .filter { projectPath(of: $0, in: root, canonicalRoot: canonicalRoot) == nil }
                    packages.append(described)

                case let .failure(failure):
                    return .failure(failure)
                }
            }
            guard followingDependencies else { break }
            toFollow += builtPaths(of: dependencies[folder] ?? [], reachedFrom: reached)
                .map { ($0, within.union([identity])) }
        }

        return .success(packages)
    }

    /// The package at `path`, the folder `folder` of the project at `root`, from its `description`.
    private static func package(
        at path: FilePath,
        inFolder folder: FilePath,
        describedAs description: Description,
        in root: FilePath,
        canonicalRoot: FilePath
    ) -> Package {
        let targets = description.targets.map { target in
            let files = (target.sources ?? []).filter { $0.hasSuffix(".swift") }.compactMap { source in
                projectPath(ofSource: joined(folder, target.path ?? "", source), in: root, canonicalRoot: canonicalRoot)
            }
            return PackageTarget(
                name: target.name,
                files: files,
                type: target.type,
                targetDependencies: target.targetDependencies ?? [],
                productDependencies: target.productDependencies ?? []
            )
        }
        return Package(
            path: path,
            targets: targets.filter { !typesNotUnderTest.contains($0.type) },
            testTargets: targets.filter { $0.type == "test" },
            products: Dictionary((description.products ?? []).map { ($0.name, $0.targets) }, uniquingKeysWith: +)
        )
    }

    /// The fields of `swift package describe --type json` that say which files a package compiles, and which targets
    /// its tests reach.
    struct Description: Decodable {
        /// The package's absolute path, with its links resolved.
        let path: String
        let dependencies: [DescriptionDependency]
        let targets: [DescriptionTarget]
        /// Its products, but its tests. Always there in what SwiftPM prints.
        let products: [DescriptionProduct]?
    }

    /// A product in a `Description`.
    struct DescriptionProduct: Decodable {
        let name: String
        let targets: [String]
    }

    /// A package `swift package describe` says a `Description`'s package depends on.
    struct DescriptionDependency: Decodable {
        /// A local package's absolute path; nil for a package from a repository or a registry.
        let path: String?
    }

    /// A target in a `Description`.
    struct DescriptionTarget: Decodable {
        /// Always there in what SwiftPM prints.
        let name: String?
        let type: String
        /// Relative to the package. A binary target has no sources.
        let path: String?
        /// Relative to `path`.
        let sources: [String]?
        /// `target_dependencies`, left out when it has none.
        let targetDependencies: [String]?
        /// `product_dependencies`, left out when it has none.
        let productDependencies: [String]?
    }

    static func describe(
        _ packagePath: FilePath,
        with swift: String,
        options: [String],
        process: ProcessFactory
    ) async -> Result<Description, Failure> {
        // `--package-path` is an option of `swift package`, not of `describe`.
        guard let described = await process().runCommand(
            url: swift,
            arguments: ["package", "--package-path", packagePath] + options + ["describe", "--type", "json"]
        ) else {
            return .failure(.couldNotRun(swift))
        }
        guard described.succeeded else {
            let error = SwiftCoverage.firstError(in: described.errors) ?? SwiftCoverage.firstLine(of: described.errors)
            return .failure(.describeFailed(packagePath: packagePath, error: error))
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let description = try? decoder.decode(Description.self, from: Data(described.output.utf8)) else {
            return .failure(.unreadableDescription(packagePath: packagePath))
        }
        // Without a manifest there, SwiftPM describes the first package in the folders above.
        guard description.path.canonicalPath == packagePath.canonicalPath else {
            return .failure(.noPackage(packagePath: packagePath))
        }

        return .success(description)
    }

    /// The value of the last `--package-path` among `arguments`, given as `--package-path <path>` or
    /// `--package-path=<path>`.
    static func packagePath(in arguments: [String]) -> String? {
        value(of: "--package-path", in: arguments)
    }

    /// The value of the last `option` among `arguments`, given as `<option> <value>` or `<option>=<value>`.
    static func value(of option: String, in arguments: [String]) -> String? {
        var value: String?
        for (index, argument) in arguments.enumerated() {
            if argument == option, index + 1 < arguments.count {
                value = arguments[index + 1]
            } else if argument.hasPrefix(option + "=") {
                value = String(argument.dropFirst(option.count + 1))
            }
        }
        return value
    }

    /// The options among `arguments` that describe is given too, in their order, each option with a value as given:
    /// `-Xmanifest <flag>` or `-Xmanifest=<flag>`.
    static func forwardedOptions(in arguments: [String]) -> [String] {
        var options: [String] = []
        for (index, argument) in arguments.enumerated() {
            let isOptionWithItsValue = forwardedOptionsWithValues.contains { argument.hasPrefix($0 + "=") }
            if forwardedFlags.contains(argument) || isOptionWithItsValue {
                options.append(argument)
            } else if forwardedOptionsWithValues.contains(argument), index + 1 < arguments.count {
                options += [argument, arguments[index + 1]]
            }
        }
        return options
    }

    /// `path`, absolute or relative to `root`, relative to the project at `root`: "" for `root` itself, nil outside it.
    /// A path that isn't there has its `..` folders taken out by name, as its links can't be resolved.
    private static func projectPath(of path: String, in root: FilePath, canonicalRoot: FilePath) -> FilePath? {
        let absolute = path.hasPrefix("/") ? path : root + "/" + path
        let resolved = absolute.canonicalPath
        let canonical = resolved == absolute ? URL(fileURLWithPath: absolute).standardized.path : resolved
        return canonical == canonicalRoot ? "" : relativePath(canonical, to: canonicalRoot)
    }

    /// `source`, relative to the project at `root`, with the links in its folders resolved, or nil if they lead
    /// outside the project. A link to the file itself is kept: the mutated file replaces it in the project's copy.
    private static func projectPath(
        ofSource source: FilePath,
        in root: FilePath,
        canonicalRoot: FilePath
    ) -> FilePath? {
        let absolute = root + "/" + source
        return relativePath(
            absolute.deletingLastPathComponent.canonicalPath + "/" + absolute.lastPathComponent,
            to: canonicalRoot
        )
    }

    /// `parts` joined by `/`, without the empty parts and `.` folders that a target at its package's root has.
    private static func joined(_ parts: String...) -> FilePath {
        parts
            .flatMap { $0.split(separator: "/") }
            .filter { $0 != "." }
            .joined(separator: "/")
    }

    /// `path` relative to `root`, if it lies inside it. Both are spelled alike: neither has its links resolved here.
    private static func relativePath(_ path: FilePath, to root: FilePath) -> FilePath? {
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : nil
    }
}
