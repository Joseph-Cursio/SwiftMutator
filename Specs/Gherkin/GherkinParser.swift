/// Reads a `.feature` file into a `GherkinDocument`. English keywords only.
public enum GherkinParser {
    /// The document `source` holds, `uri` naming it in errors. Throws a `GherkinError` for the first line it can't
    /// read, as a file that runs only part of what it says would read as passing.
    public static func parse(_ source: String, uri: String) throws -> GherkinDocument {
        var builder = DocumentBuilder(uri: uri, source: source)
        return try builder.build()
    }
}
