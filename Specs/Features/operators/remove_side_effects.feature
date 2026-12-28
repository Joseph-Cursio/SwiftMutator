# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

@operator:RemoveSideEffects
Feature: RemoveSideEffects removes a line that is there only for its effect

  Such a line is a call whose result nobody uses, or a value given to _. The mutant survives unless some test notices
  that the work wasn't done.

  Rule: A call whose result nobody uses is removed, each in a mutant of its own

    Scenario: A call is removed
      Given the Swift file:
        """swift
        func update(email: String, for userId: String) {
            var userRecord = record(for: userId)
            userRecord.email = email
            database.persist(userRecord)
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before                       | after        | description  |
        | 4    | database.persist(userRecord) | removed line | removed line |
      And the mutated code is:
        | var userRecord = record(for: userId) userRecord.email = email |

    Scenario: Each call gets a mutant that removes it alone, even beside one just like it
      Given the Swift file:
        """swift
        func refresh() {
            reload()
            log(event)
            reload()
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before     |
        | 2    | reload()   |
        | 3    | log(event) |
        | 4    | reload()   |
      And the mutated code is:
        | log(event) reload() |
        | reload() reload()   |
        | reload() log(event) |

    Scenario Outline: <code> is removed
      Given the Swift file:
        """swift
        func f() async throws {
            <code>
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | <code> |

      Examples:
        | code                   |
        | save()                 |
        | store.items.save()     |
        | store?.save()          |
        | items[0].save()        |
        | items.map(f).filter(g) |
        | { save() }()           |
        | Task { await save() }  |
        | SecItemDelete(query)   |
        | try save()             |
        | try? save()            |
        | await save()           |
        | try await save()       |
        | unsafe free(pointer)   |

    # Even one that isn't a call, as reading a property can have an effect.
    Scenario Outline: A value given to _ is removed: <code>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | <code> |

      Examples:
        | code                |
        | _ = save()          |
        | _ = self.view       |
        | let _ = save()      |
        | let _: Int = save() |
        | _ = try? save()     |

    Scenario: A closure's call is removed, and so is the call the closure is passed to
      Given the Swift file:
        """swift
        func run() {
            items.forEach { item in
                log(item)
                save(item)
            }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before                                         |
        | 3    | log(item)                                      |
        | 4    | save(item)                                     |
        | 5    | items.forEach { item in log(item) save(item) } |

    Scenario: In a run, no other operator mutates a plain call
      Given the Swift file:
        """swift
        func f() {
            save()
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RemoveSideEffects |

  Rule: A line that does anything more is left alone

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() throws {
            <code>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | code                |
        | let size = load()   |
        | let (a, b) = load() |
        | size = load()       |
        | size += load()      |
        | store.size = load() |
        | return load()       |
        | throw load()        |

    Scenario: #log(size) is left alone, as a macro is not seen as a call
      Given the Swift file:
        """swift
        func f() {
            #log(size)
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    # Only a call that is the whole line, under try, await or unsafe or not, is seen. Whether these should be is open:
    # question 4 in Docs/living-docs-review-2026-12.md.
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/567
    @undecided
    Scenario Outline: <code> is left alone, though nobody uses its result
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | code                    |
        | (save())                |
        | save()!                 |
        | save() ?? load()        |
        | ready ? save() : load() |

  Rule: A call is removed from any body

    Scenario Outline: A call in <body> is removed
      Given the Swift file:
        """swift
        <code>
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | description  |
        | removed line |

      Examples:
        | body             | code                                                            |
        | a function       | func f() { save() }                                             |
        | an initializer   | struct S { init() { save(); x = 1 } }                           |
        | a deinitializer  | class C { deinit { save() } }                                   |
        | a getter         | var x: Int { save(); return 1 }                                 |
        | a get accessor   | var x: Int { get { save(); return 1 } }                         |
        | a setter         | var x: Int { get { 1 } set { save() } }                         |
        | an observer      | var x = 1 { didSet { save() } }                                 |
        | a closure        | let f = { () -> Void in save() }                                |
        | a for loop       | func f() { for x in y { save() } }                              |
        | a while loop     | func f() { while x { save() } }                                 |
        | a repeat loop    | func f() { repeat { save() } while x }                          |
        | a guard          | func f() { guard x else { save(); return } }                    |
        | an if            | func f() { if x { save() } }                                    |
        | an else          | func f() { if x { } else { save() } }                           |
        | a do             | func f() { do { save() } }                                      |
        | a catch          | func f() { do { } catch { save() } }                            |
        | a defer          | func f() { defer { save() } }                                   |
        | a case           | func f() { switch x { case 1: save(); y = 2; default: break } } |
        | a local function | func f() { func g() { save() } }                                |

    Scenario: A file's top level is left alone
      Given the Swift file:
        """swift
        setUp()
        let size = load()
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    Scenario: A #if clause's own lines are left alone, and those of a body in it aren't
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            trace()
            if isSlow { warn() }
            #endif
            save()
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before |
        | 4    | warn() |
        | 6    | save() |

  Rule: What is left still reads as code

    # A case can't be empty. A result builder takes a do {}, and doesn't take a break.
    Scenario: A case that would be left empty gets a do {}
      Given the Swift file:
        """swift
        func handle(_ number: Int) {
            switch number {
            case 0: reset()
            default:
                // the rest
                log(number)
            }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the mutated code is:
        | do {}             |
        | // the rest do {} |

    # Joined to the line above, it would become part of the comment.
    Scenario: A statement after a removed one and a ; takes its place
      Given the Swift file:
        """swift
        func refresh() {
            ready = true // note
            reload(); size = 1
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before    |
        | reload(); |
      And the mutated code is exactly:
        """swift
            ready = true // note
            size = 1
        """

  Rule: Some calls are never removed

    A test rarely reads output and logs, or takes an assertion's failing path, and can't see what Task.yield and
    reserveCapacity change. A call that never returns, as exit, may be what ends code that must not fall out of its end.
    A call is matched by the name it is called by, not by the line's text.

    Scenario Outline: <call> is left alone
      Given the Swift file:
        """swift
        func f() async {
            <call>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | call                                            |
        | print(size)                                     |
        | debugPrint(size)                                |
        | dump(size)                                      |
        | NSLog("done")                                   |
        | os_log("done")                                  |
        | fatalError()                                    |
        | preconditionFailure()                           |
        | precondition(ready)                             |
        | assert(ready)                                   |
        | assertionFailure()                              |
        | dispatchPrecondition(condition: .onQueue(main)) |
        | exit(0)                                         |
        | _exit(0)                                        |
        | abort()                                         |
        | pthread_exit(nil)                               |
        | await Task.yield()                              |

    Scenario Outline: <call> is left alone, whatever it is called on
      Given the Swift file:
        """swift
        func f() {
            <call>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | call                             |
        | executor.assertIsolated()        |
        | MainActor.preconditionIsolated() |
        | items.reserveCapacity(10)        |

    Scenario Outline: <code> is left alone, as it calls print
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | code                        |
        | Swift.print(size)           |
        | self.print(size)            |
        | super.print(size)           |
        | save(print(size))           |
        | _ = print(size)             |
        | items.forEach { print($0) } |
        | items.forEach(print)        |

    Scenario Outline: <code> is removed, as it doesn't call print
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | <code> |

      Examples:
        | code                      |
        | printer.print(size)       |
        | printer.flush()           |
        | reprint(size)             |
        | Blueprint(size)           |
        | save("print()")           |
        | save(size) // not print() |

  Rule: A call that excludeCalls names is left alone too

    Scenario Outline: With <names> in excludeCalls, <code> is left alone
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      And excludeCalls lists "<names>"
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | names         | code                        |
        | log           | log(size)                   |
        | log           | Log.log(size)               |
        | log           | self.log(size)              |
        | log           | items.forEach(log)          |
        | log           | items.forEach(log(_:))      |
        | log           | items.forEach(self.log)     |
        | logger.debug  | items.forEach(logger.debug) |
        | log           | items.forEach { log($0) }   |
        | save, log     | log(size)                   |
        | logger.debug  | logger.debug(size)          |
        | logger.debug  | self.logger.debug(size)     |
        | logger.debug  | logger?.debug(size)         |
        | logger?.debug | logger.debug(size)          |

    # To keep a method of a value, name the value too, as logger.log does.
    Scenario Outline: With <names> in excludeCalls, <code> is still removed
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      And excludeCalls lists "<names>"
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | <code> |

      Examples:
        | names        | code                      |
        | log          | logger.log(size)          |
        | log          | login(user)               |
        | log          | items.forEach(logger.log) |
        | debug        | send(level: .debug)       |
        | logger.debug | console.debug(size)       |

  Rule: A call on a lock, or a continuation's resume, is left alone

    Without it, a later call may wait for good, and the mutant would end only at its time limit.

    Scenario Outline: A call on a lock of the file made by <type> is left alone
      Given the Swift file:
        """swift
        final class Store {
            func update() {
                lock.<method>()
                write()
            }
            private let lock = <type>
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | write() |

      Examples:
        | type                        | method    |
        | NSLock()                    | lock      |
        | NSRecursiveLock()           | unlock    |
        | NSCondition()               | broadcast |
        | NSConditionLock()           | unlock    |
        | DispatchSemaphore(value: 0) | signal    |
        | DispatchGroup()             | enter     |
        | OSAllocatedUnfairLock()     | lock      |

    Scenario Outline: A lock declared as <declaration> is known
      Given the Swift file:
        """swift
        final class Store {
            <declaration>
            func update() {
                <call>
                write()
            }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | write() |

      Examples:
        | declaration                          | call                              |
        | let lock: NSLock                     | self.lock.lock()                  |
        | var lock: NSLock?                    | lock?.lock()                      |
        | let lock: Optional<NSLock>           | lock?.lock()                      |
        | let lock: NSLocking = NSLock()       | lock.lock()                       |
        | let lock = Foundation.NSLock()       | lock.lock()                       |
        | static let lock = NSLock()           | Store.lock.lock()                 |
        | static let lock = NSLock()           | Self.lock.lock()                  |
        | let lock: OSAllocatedUnfairLock<Int> | lock.lock()                       |
        | let group = DispatchGroup()          | queue.async(execute: group.leave) |

    Scenario: A lock that is a parameter is known
      Given the Swift file:
        """swift
        func f(_ group: DispatchGroup) {
            group.leave()
            save()
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | save() |

    Scenario Outline: <call> is removed, as it leaves no lock taken
      Given the Swift file:
        """swift
        func f(lock: NSLock) {
            <call>
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | <call> |

      Examples:
        | call                     |
        | lock.withLock { save() } |
        | register(lock.name)      |

    # Whether it should be is open: question 4 in Docs/living-docs-review-2026-12.md.
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/567
    @undecided
    Scenario Outline: <call> is left alone, though it neither takes nor releases the lock
      Given the Swift file:
        """swift
        func f(lock: NSLock) {
            <call>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | call                  |
        | lock.setName("store") |
        | lock.report()         |

    Scenario: A lock made in another file isn't known
      Given the Swift file:
        """swift
        func f() {
            sharedLock.lock()
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before            |
        | sharedLock.lock() |

    Scenario Outline: <call> is left alone
      Given the Swift file:
        """swift
        func f() {
            <call>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | call                               |
        | os_unfair_lock_lock(&lock)         |
        | pthread_mutex_unlock(&lock)        |
        | _ = pthread_mutex_trylock(&lock)   |
        | pthread_rwlock_rdlock(&lock)       |
        | pthread_cond_wait(&ready, &lock)   |
        | continuation.resume()              |
        | continuation.resume(returning: 1)  |
        | self.pendingContinuation?.resume() |

    Scenario Outline: <call> is removed, as nothing in its name says it is a continuation's
      Given the Swift file:
        """swift
        func f() {
            <call>
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | <call> |

      Examples:
        | call          |
        | task.resume() |
        | resume()      |

    # Without it, a loop over the continuation's stream never ends. Whether it should be kept is open: question 4 in
    # Docs/living-docs-review-2026-12.md.
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/567
    @undecided
    Scenario: continuation.finish() is removed, as only a continuation's resume is known
      Given the Swift file:
        """swift
        func f() {
            continuation.finish()
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before                |
        | continuation.finish() |

  Rule: A line is kept where the code can't do without it

    Every mutant is built together, so one that doesn't compile costs a rebuild.

    # The project's own usage() or fail() can't be told from a call that returns.
    Scenario Outline: The last line of <code> is kept, as it may be a call that never returns
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | note(); |

      Examples:
        | code                                           | text                                                           |
        | a guard body                                   | func f() { guard ready else { note(); usage() } }              |
        | a function that returns a value                | func f() -> Int { note(); usage() }                            |
        | a function that returns Never                  | func f() -> Never { note(); usage() }                          |
        | a getter                                       | var x: Int { note(); usage() }                                 |
        | a closure that writes its type                 | let f = { () -> Int in note(); usage() }                       |
        | a closure that returns a value                 | let f = { (x: Int) in if x > 0 { return x }; note(); usage() } |
        | a closure whose variable writes its type       | let f: () -> Int = { note(); usage() }                         |
        | a closure called for its value                 | let x = { note(); usage() }()                                  |
        | a do that ends a function that returns a value | func f() -> Int { do { note(); usage() } }                     |
        | a catch that ends such a function              | func f() -> Int { do { return 1 } catch { note(); usage() } }  |
        | an else that ends such a function              | func f() -> Int { if x { return 1 } else { note(); usage() } } |
        | a case that ends such a function               | func f() -> Int { switch x { default: note(); usage() } }      |

    Scenario Outline: The last line of <code> is removed
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | note(); |
        | usage() |

      Examples:
        | code                            | text                                                 |
        | a function that returns nothing | func f() { note(); usage() }                         |
        | a function that returns Void    | func f() -> Void { note(); usage() }                 |
        | a do before a return            | func f() -> Int { do { note(); usage() }; return 1 } |
        | a closure that returns nothing  | let f = { note(); usage() }                          |

    # The build leaves such a mutant out. What a closure is passed to doesn't show in its own code.
    Scenario Outline: The last line of <code> is removed, though the mutant does not compile
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | note(); |
        | usage() |

      Examples:
        | code                                               | text                                                   |
        | a repeat that ends a function that returns a value | func f() -> Int { repeat { note(); usage() } while x } |

    # In a build where the #if holds nothing, usage() ends the guard.
    Scenario: A line before a #if that ends the code is kept
      Given the Swift file:
        """swift
        func check(_ ok: Bool) {
            guard ok else {
                note()
                usage()
                #if os(Linux)
                flush()
                #endif
            }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | note() |

    # Whether the operator should see that is open: question 4 in Docs/living-docs-review-2026-12.md.
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/567
    @undecided
    Scenario: The line before a #if whose clauses all return is kept, though it could go
      Given the Swift file:
        """swift
        func value(_ flag: Bool) -> Int {
            note(flag)
            #if DEBUG
            return 1
            #else
            return 2
            #endif
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    Scenario Outline: The one line of <code> is kept, as it may be the code's value
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | code                               | text                                                              |
        | a closure whose type isn't written | let f = items.map { transform($0) }                               |
        | a closure that writes its type     | let f = { (x: Int) -> Int in transform(x) }                       |
        | a getter                           | var total: Int { compute() }                                      |
        | a function that returns a value    | func f() -> Int { compute() }                                     |
        | a branch of an if with a value     | func f() { let x = if a { load() } else { save() } }              |
        | a case of a switch with a value    | func f() { let x = switch a { case 1: load(); default: save() } } |

    # The syntax doesn't say what forEach's closure returns.
    Scenario: The one line of a closure passed to a method that uses no value is kept too
      Given the Swift file:
        """swift
        func f() {
            items.forEach { reset($0) }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before                      |
        | items.forEach { reset($0) } |

    # It may be the closure's value.
    Scenario: An if that is the one line of a closure loses no line, when each branch is one line
      Given the Swift file:
        """swift
        let f = { (x: Bool) in
            if x { load() } else { save() }
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    # Such an if has no value.
    Scenario: An if that is the one line of a closure loses lines, when a branch has several
      Given the Swift file:
        """swift
        let f = { (x: Bool) in
            if x { note(); load() } else { save() }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | note(); |
        | load()  |
        | save()  |

    # The mutant's switch would make a statement of the branch, which has no value.
    Scenario: A branch of an if with a value loses no line, even one before a throw
      Given the Swift file:
        """swift
        func f() throws {
            let size = if ready { load() } else { note(); throw Missing() }
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    Scenario Outline: The last line of <code> is kept, as it may be what stops code from using an unset value
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | note(); |

      Examples:
        | code                              | text                                                                     |
        | an initializer                    | struct S { init() { note(); usage() } }                                  |
        | a catch after a let with no value | func f() { let x: Int; do { x = try load() } catch { note(); usage() } } |
        | a do after a let with no value    | func f() { let x: Int; do { note(); usage() } }                          |
        | an else after a let with no value | func f() { let x: Int; if ready { x = 1 } else { note(); usage() } }     |
        | a case after a let with no value  | func f() { let x: Int; switch y { default: note(); usage() } }           |
        | an if in an initializer           | struct S { init() { if ready { note(); usage() }; x = 1 } }              |

    Scenario Outline: <call> is left alone in an initializer, as the object may not be set up without it
      Given the Swift file:
        """swift
        class Child: Parent {
            convenience init(from decoder: Decoder) throws {
                setUp()
                <call>
                ready = true
            }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before  |
        | setUp() |

      Examples:
        | call                          |
        | self.init()                   |
        | super.init()                  |
        | try super.init(from: decoder) |

  Rule: A part of a result builder's value is left alone

    In a builder, a line that makes a value is a part of what the body builds, as Text("a") is in a SwiftUI view. The
    syntax doesn't say which code is a builder's, so it goes by a closure that writes no type and returns nothing, a
    mark that ends in Builder, a some type, or code that gives a value with no return: only a builder makes one of
    several lines.

    # A lowercase call may be a part too, but may also be for its effect, and is removed.
    Scenario Outline: <part> is left alone in a view
      Given the Swift file:
        """swift
        struct Row: View {
            var body: some View {
                <part>
                content(1)
            }
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before     |
        | content(1) |

      Examples:
        | part                       |
        | Text("a")                  |
        | SwiftUI.Text("a")          |
        | Text("a").bold().padding() |
        | Label.styled("a")          |
        | ForEach(items) { row($0) } |

    Scenario Outline: Text("a") is left alone in <place>
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | note() |

      Examples:
        | place                            | text                                                  |
        | a function marked with a builder | @ListBuilder func f() -> [Item] { Text("a"); note() } |
        | a property marked with a builder | @ListBuilder var x: [Item] { Text("a"); note() }      |
        | a function of a some type        | func f() -> some View { Text("a"); note() }           |
        | a closure that writes no type    | let f = { Text("a"); note() }                         |

    Scenario Outline: Text("a") is removed in <place>
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | description  |
        | removed line |

      Examples:
        | place                                               | text                                            |
        | a plain function                                    | func f() { Text("a") }                          |
        | a function with a return, which turns a builder off | func f() -> some View { Text("a"); return row } |
        | a closure that writes that it gives nothing         | let f = { () -> Void in Text("a") }             |
        | a function that gives nothing, whatever its mark    | @MainActor func f() { Text("a") }               |

    # Without a return, code that gives a value is a builder's or never returns. A builder takes none of the statements
    # below but the throws and the calls, and has no reason to end in one of those.
    Scenario Outline: Text("a") is removed in code of type <type> that never returns: <statement>
      Given the Swift file:
        """swift
        func f() throws -> <type> {
            Text("a")
            <statement>
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before    |
        | Text("a") |

      Examples:
        | type        | statement                                               |
        | Int         | throw e                                                 |
        | Int         | fatalError()                                            |
        | Int         | Swift.fatalError()                                      |
        | Int         | preconditionFailure()                                   |
        | Int         | exit(1)                                                 |
        | Int         | abort()                                                 |
        | Int         | Darwin._exit(1)                                         |
        | Int         | pthread_exit(nil)                                       |
        | Int         | if x { throw e } else if y { abort() } else { throw e } |
        | Int         | switch x { case 1: throw e; default: exit(1) }          |
        | Int         | while true { x = 1 }                                    |
        | Int         | loop: while true { x = 1 }                              |
        | Int         | repeat { x = 1 } while true                             |
        | Int         | do { throw e } catch { throw e }                        |
        | Int         | guard x else { throw e }; usage()                       |
        | Int         | defer { x = 1 }; usage()                                |
        | Never       | usage()                                                 |
        | Swift.Never | usage()                                                 |
        | Done        | return                                                  |

    # The syntax doesn't say that usage() never returns, and a type's own exit isn't the system's.
    Scenario Outline: Text("a") is left alone in code that gives a value and ends in <statement>
      Given the Swift file:
        """swift
        func f() throws -> Int {
            Text("a")
            <statement>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | statement                   |
        | usage()                     |
        | Stage.exit("b")             |
        | if x { throw e }            |
        | if x { throw e } else { y } |

    # A method of a value that a type holds isn't a part, and a Task starts work.
    Scenario Outline: <call> is removed in a closure, though it may be a builder's
      Given the Swift file:
        """swift
        let f = {
            <call>
            x = 1
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | <call> |

      Examples:
        | call                                  |
        | NotificationCenter.default.post(name) |
        | Task { await save() }                 |

    # Whether that is meant is open: question 4 in Docs/living-docs-review-2026-12.md.
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/567
    @undecided
    Scenario: A type's own method is left alone in a closure, though the closure may be no builder's
      Given the Swift file:
        """swift
        let f = {
            Metrics.record("done")
            x = 1
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    # A mutant's switch is an if.
    Scenario Outline: A builder that takes no if loses no line: <text>
      Given the Swift file:
        """swift
        <text>
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | text                                                                                           |
        | struct A: App { var body: some Scene { window(); settings() } }                                |
        | struct A: App { var body: some Scene { Group { window(); settings() }.commands(x) } }          |
        | struct B: WidgetBundle { var body: some Widget { clock(); weather() } }                        |
        | struct C: AppShortcutsProvider { static var appShortcuts: [AppShortcut] { open(); search() } } |
        | @SceneBuilder func f() -> some Scene { window(); settings() }                                  |
        | let digits = Regex { sign(); number() }                                                        |
        | let found = line.firstMatch { sign(); number() }                                               |

    # Without a builder, several lines with no return don't compile as a value.
    Scenario Outline: A builder is known by its code when <what>
      Given the Swift file:
        """swift
        struct Page: Report {
            <property> {
                Header()
                Footer()
            <end>
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

      Examples:
        | what                                             | property                                    | end |
        | its name doesn't end in Builder                  | @Markup var content: [Node]                 | }   |
        | a protocol, even in another file, has it instead | var content: [Node]                         | }   |
        | it is a written getter's                         | @Markup var content: [Node] { get           | } } |
        | it is a subscript's                              | @Markup subscript(row: Int) -> [Node]       | }   |
        | it is a subscript's written getter's             | @Markup subscript(row: Int) -> [Node] { get | } } |

    # Its last line may be what never returns, so it is kept there too.
    Scenario Outline: In <a builder> known only by its code, a line for its effect is removed, but the last
      Given the Swift file:
        """swift
        <start>
            Header()
            note()
            footer()
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before |
        | note() |

      Examples:
        | a builder            | start                              |
        | a builder's function | @Markup func content() -> [Node] { |
        | a builder's closure  | let f = { () -> [Node] in          |

  Rule: A report places the mutant where the line ends

    Scenario: A call over several lines is reported on its last
      Given the Swift file:
        """swift
        func f() {
            save(
                first,
                second
            )
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before                |
        | 5    | save( first, second ) |

    Scenario: A report leaves out the comments above the line, and keeps those beside it
      Given the Swift file:
        """swift
        func refresh() {
            // Load first.
            reload() // note
            notify(/* all */ users)
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before                  |
        | reload() // note        |
        | notify(/* all */ users) |

  Rule: A muter: comment leaves a line out

    Scenario: muter:disable-next-line and muter:disable leave out what they cover
      Given the Swift file:
        """swift
        func f() {
            // muter:disable-next-line
            save(1)
            save(2)
            // muter:disable
            save(3)
            // muter:enable
            save(4)
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before  |
        | 4    | save(2) |
        | 8    | save(4) |

    Scenario: A muter:disable-next-line above a call over several lines leaves all of it out
      Given the Swift file:
        """swift
        func f() {
            // muter:disable-next-line
            save(
                first
            )
            save(2)
        }
        """
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before  |
        | 6    | save(2) |
