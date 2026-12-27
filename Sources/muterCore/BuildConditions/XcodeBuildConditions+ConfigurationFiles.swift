import Foundation

/// A project file's objects, and where its files and groups are.
struct ProjectFile {
    let objects: [String: [String: Any]]
    /// The project object's ID.
    let rootObjectID: String
    private let mainGroup: String
    /// The folder the project's paths are relative to: the one that holds the `.xcodeproj`, unless the project moves
    /// it.
    let sourceRoot: FilePath
    /// Each object's groups: one, in a project file Xcode wrote.
    private let parents: [String: Set<String>]

    /// Nil for a file that can't be read, and for one whose project's folder is given by a variable, as SwiftMutator
    /// can't tell its value in a build, unless `takingVariablesAsWritten`, as xcodebuild does to open packages.
    init?(_ file: XcodeBuildConditions.BuildFile, takingVariablesAsWritten: Bool = false) {
        let data = Data(file.text.utf8)
        // Xcode doesn't write a project file as JSON, but opens one.
        let contents = (try? PropertyListSerialization.propertyList(from: data, format: nil))
            ?? (try? JSONSerialization.jsonObject(with: data))
        guard !file.path.isEmpty,
              let project = contents as? [String: Any],
              let projectObjects = project["objects"] as? [String: [String: Any]],
              let rootID = project["rootObject"] as? String,
              let projectObject = projectObjects[rootID],
              let mainGroupID = projectObject["mainGroup"] as? String
        else {
            return nil
        }
        let projectFolder = file.path.deletingLastPathComponent.deletingLastPathComponent
        let projectDirectory = (projectObject["projectDirPath"] as? String ?? "").expandingTildeInPath
        guard takingVariablesAsWritten || !projectDirectory.contains("$") else { return nil }

        self.objects = projectObjects
        self.rootObjectID = rootID
        self.mainGroup = mainGroupID
        sourceRoot = projectDirectory.hasPrefix("/")
            ? projectDirectory
            : projectDirectory.isEmpty ? projectFolder : projectFolder + "/" + projectDirectory
        var groupParents: [String: Set<String>] = [:]
        for (id, object) in projectObjects {
            for child in object["children"] as? [String] ?? [] {
                groupParents[child, default: []].insert(id)
            }
        }
        self.parents = groupParents
    }

    /// Where the file or group `id` is, as Xcode resolves it; nil if SwiftMutator can't tell.
    func location(of id: String) -> FilePath? {
        unnormalizedLocation(of: id).map(XcodeBuildConditions.lexicallyNormalized)
    }

    /// A project file is a tree, but one Xcode didn't write may not be, so this gives up on an object in more than one
    /// group, or in a group that is itself in it.
    private func unnormalizedLocation(of id: String) -> FilePath? {
        var (current, visited, path) = (id, Set<String>(), "")
        while visited.insert(current).inserted, let object = objects[current] {
            let named = object["path"] as? String ?? ""
            guard !named.contains("$") else { return nil }
            path = [named, path].filter { !$0.isEmpty }.joined(separator: "/")
            // Xcode takes an absolute path as it is, whatever it is relative to.
            if named.hasPrefix("/") {
                return path
            }
            let groups = parents[current] ?? []
            switch object["sourceTree"] as? String {
            case "<group>" where groups.count == 1:
                current = groups.first ?? current

            case "SOURCE_ROOT", "<group>" where current == mainGroup && groups.isEmpty:
                return path.isEmpty ? sourceRoot : sourceRoot + "/" + path

            default:
                return nil
            }
        }
        return nil
    }
}

extension XcodeBuildConditions {
    /// Whether a project file or build configuration file has a target build with settings from a build configuration
    /// file the scan didn't read: one outside the project, or where SwiftMutator can't tell, as when a build file moves
    /// the folder paths are resolved from. It goes by where each file is, not by its name, which an in-project file of
    /// the same name may have.
    static func namesAnUnreadConfigurationFile(_ buildFiles: [BuildFile]) -> Bool {
        let read = Set(buildFiles.filter { $0.name.hasSuffix(".xcconfig") }.map(\.path.canonicalPath))
        let movesTheProjectFolder = buildFiles.contains { file in
            buildSettings(in: file).map { $0.contains { projectFolderSettings.contains($0.name) } } ?? true
        }
        return movesTheProjectFolder || buildFiles.contains { file in
            let named: [FilePath]?
            if file.name == "project.pbxproj" {
                named = configurationFiles(ofProject: file)
            } else if file.name.hasSuffix(".xcconfig") {
                named = configurationFiles(includedBy: file)
            } else {
                return false
            }
            return named.map { !$0.allSatisfy { read.contains($0.canonicalPath) } } ?? true
        }
    }

    /// The settings that say where a project's folder is, which paths in its project file are resolved from.
    static let projectFolderSettings: Set = ["PROJECT_DIR", "SRCROOT", "SOURCE_ROOT"]

    /// Where the build configuration files are that a project file's build configurations are based on: by a file
    /// reference, through its groups, or by a path in a folder Xcode syncs with its group. Nil if SwiftMutator can't
    /// tell where one is, as for a project file it can't read, or a path from a variable or a source tree of the
    /// user's.
    static func configurationFiles(ofProject file: BuildFile) -> [FilePath]? {
        // A build configuration's settings come from a file only through these.
        guard file.text.contains("baseConfigurationReference") else { return [] }
        guard let project = ProjectFile(file) else { return nil }

        var files: [FilePath] = []
        for object in project.objects.values {
            let reference = object["baseConfigurationReference"] as? String
            let anchor = object["baseConfigurationReferenceAnchor"] as? String
            let relativePath = object["baseConfigurationReferenceRelativePath"] as? String
            if let reference {
                guard let location = project.location(of: reference) else { return nil }
                files.append(location)
            }
            if anchor != nil || relativePath != nil {
                guard let anchor, let relativePath, !relativePath.contains("$"),
                      let folder = project.location(of: anchor)
                else {
                    return nil
                }
                let path = relativePath.hasPrefix("/") ? relativePath : folder + "/" + relativePath
                files.append(lexicallyNormalized(path))
            }
        }
        return files
    }

    /// Where the projects are that a project file references. Nil if SwiftMutator can't tell where one is.
    static func referencedProjects(ofProject file: BuildFile) -> [FilePath]? {
        guard file.text.contains("wrapper.pb-project") else { return [] }
        guard let project = ProjectFile(file) else { return nil }

        var projects: [FilePath] = []
        for (id, object) in project.objects {
            let type = object["lastKnownFileType"] as? String ?? object["explicitFileType"] as? String
            guard type == "wrapper.pb-project" else { continue }
            guard let location = project.location(of: id) else { return nil }
            projects.append(location)
        }
        return projects
    }

    /// Where the build configuration files are that a build configuration file includes, by `#include "…"` or
    /// `#include? "…"`, relative to its folder. Nil if SwiftMutator can't tell where one is, as for a path from a
    /// variable or `<DEVELOPER_DIR>`, or for a line Xcode may read as a directive that it can't.
    static func configurationFiles(includedBy file: BuildFile) -> [FilePath]? {
        let blanks: Set<Character> = [" ", "\t", "\u{0B}", "\u{0C}"]
        let folder = file.path.deletingLastPathComponent
        var files: [FilePath] = []
        for line in file.text.split(whereSeparator: \.isNewline) {
            let directive = line.drop { blanks.contains($0) }
            guard directive.first == "#" else { continue }
            // Xcode skips blanks between the `#` and the directive's name.
            var rest = directive.dropFirst().drop { blanks.contains($0) }
            guard rest.hasPrefix("include") else { return nil }
            rest = rest.dropFirst("include".count)
            if rest.first == "?" {
                rest = rest.dropFirst()
            }
            rest = rest.drop { blanks.contains($0) }
            guard rest.first == "\"" else { return nil }
            let path = String(rest.dropFirst().prefix { $0 != "\"" })
            guard !path.isEmpty, !path.hasPrefix("<"), !path.contains("$") else { return nil }
            if path.hasPrefix("/") {
                files.append(path)
            } else {
                guard !file.path.isEmpty else { return nil }
                // Xcode follows an include's path through links as it goes, as `canonicalPath` does.
                files.append(folder + "/" + path)
            }
        }
        return files
    }

    /// The build settings a project file or build configuration file assigns, by name without the conditions in
    /// brackets, with their values as written. Nil if SwiftMutator can't read them all.
    static func buildSettings(in file: BuildFile) -> [(name: String, value: String)]? {
        if file.name == "project.pbxproj" {
            if let project = ProjectFile(file) {
                return project.objects.values.flatMap { object in
                    (object["buildSettings"] as? [String: Any] ?? [:]).map { key, value in
                        let text = (value as? [String])?.joined(separator: " ") ?? value as? String ?? ""
                        return (settingName(key), text)
                    }
                }
            }
            // Not a project file Xcode wrote, so read as lines, unless a value is a list, which spans several.
            let settings = settingAssignments(inLines: file.text)
            return settings.contains { $0.value.hasPrefix("(") } ? nil : settings
        }
        return file.name.hasSuffix(".xcconfig") ? settingAssignments(inLines: file.text) : []
    }

    /// Each `NAME = value`, `NAME[sdk=…] = value` or `"NAME[…]" = "value";` on a line of its own.
    private static func settingAssignments(inLines text: String) -> [(name: String, value: String)] {
        let isPartOfAName: (Character) -> Bool = { $0.isLetter || $0.isNumber || $0 == "_" }
        return text.split(whereSeparator: \.isNewline).compactMap { line in
            var rest = line.drop { $0 == " " || $0 == "\t" }
            if rest.first == "\"" {
                rest = rest.dropFirst()
            }
            let name = String(rest.prefix(while: isPartOfAName))
            guard !name.isEmpty else { return nil }
            rest = rest.dropFirst(name.count)
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                rest = rest[rest.index(after: close)...]
            }
            if rest.first == "\"" {
                rest = rest.dropFirst()
            }
            rest = rest.drop { $0 == " " || $0 == "\t" }
            guard rest.first == "=" else { return nil }
            var value = rest.dropFirst().components(separatedBy: "//")[0].trimmingCharacters(in: .whitespaces)
            if value.hasSuffix(";") {
                value.removeLast()
            }
            return (name, value.trimmingCharacters(in: CharacterSet(charactersIn: "\" ")))
        }
    }

    private static func settingName(_ key: String) -> String {
        String(key.trimmingCharacters(in: CharacterSet(charactersIn: "\"")).prefix { $0 != "[" })
    }

    /// `path` with each `..` taking off the folder before it, as Xcode resolves a project file's paths, whatever links
    /// there are on the way.
    static func lexicallyNormalized(_ path: FilePath) -> FilePath {
        var components: [Substring] = []
        for component in path.split(separator: "/", omittingEmptySubsequences: true) {
            switch component {
            case ".":
                continue

            case "..":
                if let last = components.last, last != ".." {
                    components.removeLast()
                } else if !path.hasPrefix("/") {
                    components.append(component)
                }

            default:
                components.append(component)
            }
        }
        return (path.hasPrefix("/") ? "/" : "") + components.joined(separator: "/")
    }
}

extension XcodeBuildConditions {
    /// Whether a condition some target builds with may be put together from a setting, as `EDITION_$(EDITION)`,
    /// `$(NAME:upper)` or `$(FLAGS_$(CONFIGURATION))` make one, or come from a setting whose value SwiftMutator can't
    /// see, as `-D$(TARGET_NAME)` does: then it is a word in no build file. It follows each setting that the settings
    /// conditions are in refer to, through the build files, the command's `NAME=value` settings and the environment.
    static func mayComposeConditions(
        _ buildFiles: [BuildFile],
        _ arguments: [String],
        _ environment: [String: String]
    ) -> Bool {
        guard let values = settingValues(buildFiles, arguments, environment) else { return true }

        var toFollow = ["SWIFT_ACTIVE_COMPILATION_CONDITIONS", "OTHER_SWIFT_FLAGS"]
        var followed: Set<String> = []
        while let name = toFollow.popLast() {
            guard followed.insert(name).inserted else { continue }
            for value in values[name] ?? [] {
                guard let references = plainReferences(in: value) else { return true }
                for reference in references where reference != "inherited" {
                    // One Xcode sets itself, as `TARGET_NAME` or `CURRENT_ARCH`, may differ by target.
                    guard values[reference] != nil else { return true }
                    toFollow.append(reference)
                }
            }
        }
        return false
    }

    /// The values each setting has in the build files, the command's `NAME=value` settings and the environment. Nil
    /// if a build file's settings can't be read.
    private static func settingValues(
        _ buildFiles: [BuildFile],
        _ arguments: [String],
        _ environment: [String: String]
    ) -> [String: [String]]? {
        var values: [String: [String]] = [:]
        for file in buildFiles {
            guard let settings = buildSettings(in: file) else { return nil }
            for (name, value) in settings {
                values[name, default: []].append(value)
            }
        }
        for argument in arguments where !argument.hasPrefix("-") {
            guard let equals = argument.firstIndex(of: "=") else { continue }
            let name = settingName(String(argument[..<equals]))
            values[name, default: []].append(String(argument[argument.index(after: equals)...]))
        }
        for (name, value) in environment {
            values[name, default: []].append(value)
        }
        return values
    }

    /// The settings `value` refers to, as `$(NAME)`, `${NAME}` or `$NAME`, each a word of its own or after `-D`. Nil
    /// if one is glued to more of a name, takes an operator, as `$(NAME:upper)`, or holds another reference.
    private static func plainReferences(in value: String) -> [String]? {
        let isPartOfAName: (Character) -> Bool = { $0.isLetter || $0.isNumber || $0 == "_" }
        let characters = Array(value)
        var names: [String] = []
        var index = 0
        while index < characters.count {
            guard characters[index] == "$" else {
                index += 1
                continue
            }
            let name: String
            let end: Int
            let closers: [Character: Character] = ["(": ")", "{": "}"]
            if index + 1 < characters.count, let close = closers[characters[index + 1]] {
                guard let closing = characters[(index + 2)...].firstIndex(of: close) else { return nil }
                name = String(characters[(index + 2) ..< closing])
                end = closing + 1
            } else {
                name = String(characters[(index + 1)...].prefix(while: isPartOfAName))
                end = index + 1 + name.count
            }
            let before = characters[..<index]
            let gluedBefore = before.last.map(isPartOfAName) == true && Array(before.suffix(2)) != ["-", "D"]
            let gluedAfter = end < characters.count && isPartOfAName(characters[end])
            guard !name.isEmpty, name.allSatisfy(isPartOfAName), !gluedBefore, !gluedAfter else { return nil }
            names.append(name)
            index = end
        }
        return names
    }
}
