extension String {
    /// The `project.pbxproj` of an Xcode project with a local package reference to `../Core`.
    static let projectOpeningCore = """
    {objects = {
    L = {isa = XCLocalSwiftPackageReference; relativePath = ../Core; };
    M = {isa = PBXGroup; children = (); sourceTree = "<group>"; };
    P = {isa = PBXProject; mainGroup = M; packageReferences = (L, ); };
    }; rootObject = P; }
    """
}
