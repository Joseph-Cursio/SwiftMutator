# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

Feature: Some code has no place for a mutant's switch

  All mutants are in one build, each in a branch of a switch around a copy of the code it changes. Some code can't hold
  a switch and still compile. A mutant there is dropped, and the run says how many were. Most scenarios here look for a
  comparison, which RelationalBoundary changes from > to >=, as it is easy to see.

  Rule: At a file's top level, the switch goes around one value or statement

    In a body, it goes around the whole list of statements. An if around an import or a type doesn't compile, so there
    it goes around less. The mutated code below is what the mutant's branch holds.

    Scenario Outline: In <code>, the switch goes around <what>
      Given the Swift file:
        """swift
        import Foundation
        <text>
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | <mutated> |
      And no mutants are dropped

      Examples:
        | code                         | what          | text                                      | mutated                           |
        | a global                     | its value     | let isBig = count > 1                     | count >= 1                        |
        | a stored property            | its value     | struct S { var isBig = count > 1 }        | count >= 1                        |
        | a static property            | its value     | enum E { static let isBig = count > 1 }   | count >= 1                        |
        | a property with an attribute | its value     | struct S { @State var isBig = count > 1 } | count >= 1                        |
        | a default argument           | the default   | func load(retry: Bool = count > 1) {}     | count >= 1                        |
        | an assignment                | the statement | isBig = count > 1                         | isBig = count >= 1                |
        | a call                       | the statement | print(count > 1)                          | print(count >= 1)                 |
        | an if's condition            | the if        | if count > 1 { run() }                    | if count >= 1 { run() }           |
        | a guard with no let or case  | the guard     | guard count > 1 else { exit(1) }          | guard count >= 1 else { exit(1) } |
        | a macro in a value           | the value     | let isBig = #Predicate { $0 > 1 }         | #Predicate { $0 >= 1 }            |
        | a closure before a ??        | the value     | let big = sizes.first { $0 > 1 } ?? 0     | sizes.first { $0 >= 1 } ?? 0      |

    Scenario Outline: In <code>, the switch goes around the statements of the body
      Given the Swift file:
        """swift
        import Foundation
        <text>
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | <mutated> |
      And no mutants are dropped

      Examples:
        | code                                 | text                                         | mutated                  |
        | a function                           | func f() -> Bool { log(); return count > 1 } | log(); return count >= 1 |
        | an if's body                         | if ready { log(); check(count > 1) }         | log(); check(count >= 1) |
        | a closure in a global's value        | let big = sizes.filter { $0 > 1 }            | $0 >= 1                  |
        | a closure that is a default argument | func f(isBig: () -> Bool = { count > 1 }) {} | count >= 1               |

  Rule: A mutant in code at the top level that can hold no switch is dropped

    # The reason is what --verbose prints.
    Scenario Outline: <code> has no place for a switch
      Given the Swift file:
        """swift
        import Foundation
        <text>
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants
      And the dropped mutants are:
        | line | before | after | reason                                                            |
        | 2    | >      | >=    | in code at a file's or a type's top level that can hold no switch |

      Examples:
        | code                              | text                                                  |
        | A macro on its own in a file      | #Preview { Row(isBig: count > 1) }                    |
        | A macro on its own in a type      | struct S { #Stub(count > 1) }                         |
        | An attribute's argument           | @Wrapper(count > 1) var size = 1                      |
        | A guard let                       | guard let name = find(count > 1) else { exit(1) }     |
        | A guard case                      | guard case .ready = state(count > 1) else { exit(1) } |
        | A condition beside a guard's let  | guard count > 1, let name else { exit(1) }            |
        | A value that starts with #line    | let isLate = #line > 1                                |
        | A non-escaping function's default | func f(act: () -> Void = count > 1 ? run : stop) {}   |

    # The switch goes around all the function's statements.
    Scenario Outline: In a function, <code> has a place
      Given the Swift file:
        """swift
        import Foundation
        func f() {
            <text>
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 3    |
      And no mutants are dropped

      Examples:
        | code                              | text                                                 |
        | a macro on its own                | #expect(count > 1)                                   |
        | an attribute's argument           | @Wrapper(count > 1) var size = 1                     |
        | a guard let                       | guard let name = find(count > 1) else { return }     |
        | a guard case                      | guard case .ready = state(count > 1) else { return } |
        | a value that starts with #line    | let isLate = #line > 1                               |
        | a non-escaping function's default | func g(act: () -> Void = count > 1 ? run : stop) {}  |

    # A run adds one of Foundation, which a switch needs, before it looks for mutants.
    Scenario: A file with no import is no different
      Given the Swift file:
        """swift
        guard let name = find(count > 1) else { exit(1) }
        print(name, count > 1)
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | print(name, count >= 1) |
      And the dropped mutants are:
        | line |
        | 1    |

    Scenario Outline: The default of <parameter> has a place
      Given the Swift file:
        """swift
        import Foundation
        func f(act: <type> = <value>) {}
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | <mutated> |
      And no mutants are dropped

      Examples:
        | parameter            | type                    | value                  | mutated                 |
        | an escaping function | @escaping () -> Void    | count > 1 ? run : stop | count >= 1 ? run : stop |
        | an optional function | (() -> Void)?           | count > 1 ? run : nil  | count >= 1 ? run : nil  |
        | an autoclosure       | @autoclosure () -> Bool | count > 1              | count >= 1              |

    # Only an alias the file declares is followed. The syntax doesn't say what one from another file stands for.
    Scenario Outline: The default of a non-escaping function type <how> has no place for a switch
      Given the Swift file:
        """swift
        <first>
        func f(act: <type> = count > 1 ? run : stop) {}
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants
      And the dropped mutants are:
        | line |
        | 2    |

      Examples:
        | how                           | first                                   | type         |
        | in parentheses                | import Foundation                       | (() -> Void) |
        | behind a typealias            | typealias Act = () -> Void              | Act          |
        | behind a type's own typealias | struct S { typealias Act = () -> Void } | S.Act        |

    Scenario: The default of a type the file doesn't declare has a place
      Given the Swift file:
        """swift
        import Foundation
        func f(act: Act = count > 1 ? run : stop) {}
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | count >= 1 ? run : stop |
      And no mutants are dropped

  Rule: In a #if clause, the switch goes around the #if when the code after it depends on the clause

    A #if isn't a scope: what a clause declares is there after the #endif, and its defer runs at the end of the code
    around the #if. Inside a switch's if, both would end with the clause.

    Scenario Outline: With only <code> in the clause, the switch goes around its statements
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            <text>
            #endif
            print(size)
        }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | <mutated> |
      And no mutants are dropped

      Examples:
        | code                | text                              | mutated                            |
        | a call              | log(count > 1)                    | log(count >= 1)                    |
        | a loop              | while count > 1 { step() }        | while count >= 1 { step() }        |
        | a guard with no let | guard count > 1 else { return }   | guard count >= 1 else { return }   |
        | a #warning          | #warning("later"); log(count > 1) | #warning("later"); log(count >= 1) |

    Scenario: With a declaration in the clause, the switch goes around the #if
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            let size = count > 1 ? 2 : 1
            #endif
            print(size)
        }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | #if DEBUG let size = count >= 1 ? 2 : 1 #endif print(size) |
      And no mutants are dropped

    Scenario Outline: With <code> in the clause, the switch goes around the #if
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            <text>
            #endif
            print(size)
        }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | #if DEBUG <mutated> #endif print(size) |
      And no mutants are dropped

      Examples:
        | code               | text                                                     | mutated                                                   |
        | a guard let        | guard let size = find(count > 1) else { return }         | guard let size = find(count >= 1) else { return }         |
        | a guard case       | guard case let size? = find(count > 1) else { return }   | guard case let size? = find(count >= 1) else { return }   |
        | a guard #available | guard count > 1, #available(macOS 27, *) else { return } | guard count >= 1, #available(macOS 27, *) else { return } |
        | a defer            | defer { log(count) }; log(count > 1)                     | defer { log(count) }; log(count >= 1)                     |
        | a macro on its own | #names; log(count > 1)                                   | #names; log(count >= 1)                                   |

    Scenario: With another #if in the clause, the switch goes around the outer #if
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            log(count > 1)
            #if os(iOS)
            let size = 1
            #endif
            #endif
            print(size)
        }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | #if DEBUG log(count >= 1) #if os(iOS) let size = 1 #endif #endif print(size) |
      And no mutants are dropped

    # Around the #if is then the file, which can hold no switch.
    Scenario Outline: At a file's top level, <code> in a clause has no place for a switch
      Given the Swift file:
        """swift
        #if DEBUG
        <text>
        #endif
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants
      And the dropped mutants are:
        | line |
        | 2    |

      Examples:
        | code               | text                                              |
        | a macro on its own | #Preview { Row(isBig: count > 1) }                |
        | a guard let        | guard let name = find(count > 1) else { exit(1) } |

    Scenario: At a file's top level, a statement beside a defer in a clause is switched alone
      Given the Swift file:
        """swift
        #if DEBUG
        defer { log() }
        print(count > 1)
        #endif
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | print(count >= 1) |
      And no mutants are dropped

  Rule: A mutant in a closure whose capture list holds a #if is dropped

    # The parser misreads where such a closure starts, so a switch would take in part of its first line.
    Scenario: The code of a closure with a #if in its capture list has no place for a switch
      Given the Swift file:
        """swift
        func f() {
            let act = { [box = base
                #if DEBUG
                .logged
                #endif
            ] in
                run(count > 1)
            }
            log(count > 1)
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 9    |
      And the dropped mutants are:
        | line | reason                                                                        |
        | 7    | in a closure whose capture list holds an `#if`, which SwiftMutator can't read |

    Scenario: With no #if in the list, it has a place
      Given the Swift file:
        """swift
        func f() {
            let act = { [box = base.logged] in
                run(count > 1)
            }
        }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | run(count >= 1) |
      And no mutants are dropped

  Rule: In a body of a some type, or a value, a nested mutant that could change its type is dropped

    If the code around it has a mutant too, that one's switch is an if expression, whose branches must all have one
    type. A nested switch in a result builder's closure gives one of them another. Only the compiler knows which
    closures are builders', so SwiftMutator goes by the shape of the code.

    Scenario Outline: In <code>, only the outer mutant is kept
      Given the Swift file:
        """swift
        <opening>
            Button { act() } label: {
                Image(count > 1)
            }
            .label(count > 1)
        <end>
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 5    |
      And the dropped mutants are:
        | line | reason                                                         |
        | 3    | nested in a `some` body or a value that has mutants of its own |

      Examples:
        | code                                | opening                                                                  | end |
        | a getter of a some type             | var toggle: some View {                                                  | }   |
        | a get of a some type                | var toggle: some View { get {                                            | } } |
        | a function of a some type           | func toggle() -> some View {                                             | }   |
        | a function of an optional some type | func toggle() -> (some View)? {                                          | }   |
        | a subscript of a some type          | subscript(row: Int) -> some View {                                       | }   |
        | a makeBody of a project's own style | struct Big: CardStyle { func makeBody(configuration: Int) -> some View { | } } |

    # ViewBuilder takes a nested switch's if. These protocols make their member a builder's, and a project's own may
    # not, so a function has to be in a type or extension that names one of them. A type named without some is
    # taken to be the same in every branch.
    Scenario Outline: In <code>, both mutants are kept
      Given the Swift file:
        """swift
        <opening>
            Button { act() } label: {
                Image(count > 1)
            }
            .label(count > 1)
        <end>
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 3    |
        | 5    |
      And no mutants are dropped

      Examples:
        | code                         | opening                                                                              | end |
        | a View's body                | var body: some View {                                                                | }   |
        | a ViewModifier's body        | struct Big: ViewModifier { func body(content: Content) -> some View {                | } } |
        | a style's makeBody           | struct Big: ButtonStyle { func makeBody(configuration: Configuration) -> some View { | } } |
        | a PreviewProvider's previews | struct Rows: PreviewProvider { static var previews: some View {                      | } } |
        | a getter with a builder      | @ViewBuilder var toggle: some View {                                                 | }   |
        | a function with a builder    | @ViewBuilder func toggle() -> some View {                                            | }   |
        | a function of a named type   | func toggle() -> Toggle {                                                            | }   |
        | a function of an any type    | func toggle() -> any View {                                                          | }   |

    # A return turns the builder off, so each branch of the switch has to give one type.
    Scenario Outline: With a return in <code>, only the outer mutant is kept
      Given the Swift file:
        """swift
        <opening>
            let isOff = count > 1
            return Button { act() } label: { Image(count > 1) }
                .disabled(isOff)
        <end>
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 2    |
      And the dropped mutants are:
        | line |
        | 3    |

      Examples:
        | code                      | opening                                   | end |
        | a View's body             | var body: some View {                     | }   |
        | a function with a builder | @ViewBuilder func toggle() -> some View { | }   |
        | a type's closure          | let toggle = GeometryReader { frame in    | }   |
        | an overlay's closure      | let toggle = text.overlay {               | }   |

    Scenario Outline: In a body of a some type, a mutant in <code> is kept, as it can't change the type
      Given the Swift file:
        """swift
        var toggle: some View {
            <nested>
            return Toggle(count > 1)
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 2    |
        | 3    |
      And no mutants are dropped

      Examples:
        | code                       | nested                                                          |
        | an if's body               | if ready { log(count > 1) }                                     |
        | a condition                | if sizes.contains(where: { $0 > 1 }) { log() }                  |
        | a nested function          | func isBig() -> Bool { count > 1 }                              |
        | a call that is a statement | sizes.forEach { log($0 > 1) }                                   |
        | a Button's action          | let button = Button(title) { check(count > 1) }                 |
        | an action's closure        | let button = Button(action: { check(count > 1) }, label: label) |
        | an onAppear                | let text = Text(title).onAppear { check(count > 1) }            |
        | an AnyView                 | let view = AnyView(Stack { Text(count > 1) })                   |
        | a closure with a return    | let names = List { sizes.map { one in return one > 1 } }        |
        | a closure's written type   | let isBig = sizes.map { (one: Int) -> Bool in one > 1 }         |

    Scenario Outline: In a body of a some type, a mutant in <code> is dropped, as it can change the type
      Given the Swift file:
        """swift
        var toggle: some View {
            <nested>
            return Toggle(count > 1)
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 3    |
      And the dropped mutants are:
        | line |
        | 2    |

      Examples:
        | code                                                     | nested                                                        |
        | an assigned value                                        | row = Stack { Text(count > 1) }                               |
        | an argument's closure                                    | rows.append(Stack { Text(count > 1) })                        |
        | one of a ternary's two values                            | let view = AnyView(ready ? Stack { Text(count > 1) } : other) |
        | the closure a view of the project's own calls its action | let view = Empty(action: { Text(count > 1) })                 |

    # It would compile, but overlay { … } is written the same way, and wouldn't. Should filter be known by its name?
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/566
    @undecided
    Scenario: In a body of a some type, a mutant in another function's closure is dropped
      Given the Swift file:
        """swift
        var toggle: some View {
            let big = sizes.filter { $0 > 1 }
            return Toggle(count > 1)
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 3    |
      And the dropped mutants are:
        | line |
        | 2    |

    Scenario: A nested mutant is kept when there is none around it
      Given the Swift file:
        """swift
        var toggle: some View {
            Button { act() } label: {
                Image(count > 1)
            }
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 3    |
      And no mutants are dropped

    Scenario: A nested mutant is dropped for another operator's mutant around it
      Given the Swift file:
        """swift
        var toggle: some View {
            Button(action: act) {
                Image(isOn ? 1 : 2)
            }
            .label(first ?? second)
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceNilCoalescing |
      And the dropped mutants are:
        | line | operator    |
        | 3    | SwapTernary |

    # Each branch of the switch would declare the type again, and so give another one. A nested mutant has a switch of
    # its own, which holds no declaration.
    Scenario Outline: In a body of a some type that gives <code> declared in it, only the nested mutant is kept
      Given the Swift file:
        """swift
        func toggle() -> some View {
            <declaration>
            return Stack { Image(count > 1) }
                .title(<value>, isBig: count > 1)
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 3    |
      And the dropped mutants are:
        | line | reason                                                      |
        | 4    | in a `some` body whose value can have a type declared in it |

      Examples:
        | code                          | declaration                                 | value      |
        | a function of a some type     | func title() -> some View { Text("title") } | title()    |
        | a property of a some type     | var title: some View { Text("title") }      | title      |
        | a constant of a some type     | let title: some View = Text("title")        | title      |
        | a view                        | struct Title: View {}                       | Title()    |
        | a type that another type uses | struct Row {}; let rows = [Row()]           | rows       |
        | a key without values          | enum Width: Key {}                          | Width.self |

    # The two values must have one type, and the switch would change the type of one.
    Scenario: In a body with two returns that gives a type declared in it, the nested mutant is dropped as well
      Given the Swift file:
        """swift
        func toggle() -> some View {
            struct Title: View {}
            if isEmpty { return Stack { Title() } }
            return Stack { Title(isBig: count > 1) }.disabled(count > 1)
        }
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants
      And the dropped mutants are:
        | line | reason                                                         |
        | 4    | nested in a `some` body or a value that has mutants of its own |
        | 4    | in a `some` body whose value can have a type declared in it    |

    Scenario Outline: In a body of a some type whose value can't have the type of <code> declared in it, its mutant is kept
      Given the Swift file:
        """swift
        func toggle() -> some View {
            <declaration>
            return Toggle(<value>, isBig: count > 1)
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 3    |
      And no mutants are dropped

      Examples:
        | code                          | declaration                                  | value                |
        | a place for constants         | enum Layout { static let width = 1 }         | Layout.width         |
        | a type used for a typed value | struct Row {}; let size: Int = [Row()].count | size                 |
        | a view in an AnyView          | struct Title: View {}                        | AnyView(Title())     |
        | a function of a named type    | func title() -> Text { Text("title") }       | title()              |
        | an enum in a condition        | enum Size { case big }; let size = Size.big  | size == .big ? 1 : 2 |
        | a list that is counted        | struct Row {}; let rows = [Row()]            | rows.count           |

    # Stack may be a generic type, whose type depends on what the closure gives.
    Scenario Outline: In a value with <type>, a mutant in a type's closure is dropped
      Given the Swift file:
        """swift
        let row<annotation> = Stack {
            Text(count > 1)
        }
        .padding(count > 1)
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 4    |
      And the dropped mutants are:
        | line | reason                                                         |
        | 2    | nested in a `some` body or a value that has mutants of its own |

      Examples:
        | type                                         | annotation  |
        | no type named                                |             |
        | a some type                                  | : some View |
        | its generic type named without what it holds | : Stack     |
        | that type, optional                          | : Stack?    |

    Scenario: In a value with no other mutant, a mutant in a type's closure is kept
      Given the Swift file:
        """swift
        let row = Stack {
            Text(count > 1)
        }
        .padding(count)
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 2    |
      And no mutants are dropped

    # Both are guesses. With a generic function, the build can fail, and both are then build errors.
    Scenario Outline: In a value with <what>, a mutant in a closure is kept
      Given the Swift file:
        """swift
        let row<annotation> = <call> {
            Text(count > 1)
        }
        .padding(count > 1)
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line |
        | 2    |
        | 4    |
      And no mutants are dropped

      Examples:
        | what                 | annotation | call  |
        | its type named       | : Row      | Stack |
        | a function's closure |            | stack |

  Rule: What is counted as dropped, and for which reason

    Scenario: Code a muter: comment leaves out is not counted
      Given the Swift file:
        """swift
        import Foundation
        // muter:disable-next-line
        #Preview { Row(isBig: count > 1) }
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants
      And no mutants are dropped

    Scenario: In a #if branch the build leaves out, the reason is the #if
      Given the Swift file:
        """swift
        import Foundation
        #if os(iOS)
        #Preview { Row(isBig: count > 1) }
        #endif
        """
      And the build is for macOS
      When RelationalBoundary looks for mutants
      Then there are no mutants
      And the dropped mutants are:
        | line | reason                                        |
        | 3    | in an `#if` branch this build doesn't compile |

    Scenario: Each operator's mutant is counted, though the code is the same
      Given the Swift file:
        """swift
        import Foundation
        #Preview { log(count > 1) }
        let isBig = true
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral |
      And the dropped mutants are:
        | line | operator                      |
        | 2    | RelationalOperatorReplacement |
        | 2    | RelationalBoundary            |
        | 2    | RelationalOperatorReplacement |
