import Foundation

extension LocalPackageDependencies {
    private static let lineComment = #"(?m)^[ \t]*//.*$"#
    /// What a manifest reads files, its repository, its working folder, the time or another program's output with.
    private static let outsideLook = #"\b(?:FileManager|FileHandle|InputStream|UserDefaults|gitInformation"#
        + #"|currentDirectoryPath|\w*contentsOf\w*|checkResource\w*|resourceValues"#
        + #"|(?:Process|Date|\w*open\w*|\w*stat|access|getcwd|readlink|realpath|system)\s*\()"#

    /// Whether a manifest of the package in `folder` looks at files, its repository or the folder it is evaluated in,
    /// as one that names a local package only if it's there. SwiftPM caches what a manifest gives by its path, text
    /// and environment, so the tests can be built with what it gave before such a thing changed, and it evaluates a
    /// dependency's in the tested package's folder: describe's answer may not be the one the tests are built with.
    static func looksBeyondItsText(_ folder: URL) -> Bool {
        packageManifests(in: folder).contains { manifest in
            guard let text = try? String(contentsOf: manifest, encoding: .utf8) else { return true }
            let code = NSRegularExpression.regexWithPattern(lineComment)
                .stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
            return code.range(of: outsideLook, options: .regularExpression) != nil
        }
    }
}
