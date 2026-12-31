# Mutation Operators
SwiftMutator uses **mutation operators** to generate mutants in your source code. This is the list of currently available mutation operators.

No operator mutates the condition of a `#if` or `#elseif`. Such a mutant would change which branch compiles, and a branch written for another platform may not build, which would fail the build every mutant shares. This doesn't change what happens to the code inside the clauses.

## Relational Operator Replacement
The relational operator replacement operator, `RelationalOperatorReplacement`, gives each comparison the mutants of Kaminski, Ammann and Offutt's sufficient set ("Better Predicate Testing", 2011), based on this table:

Original | Swapped to | Constant
---------|------------|---------
`<` | `!=` | `false`
`<=` | `==` | `true`
`>` | `!=` | `false`
`>=` | `==` | `true`
`==` | | `true`, and `false`
`!=` | | `true`, and `false`

So an ordering comparison gets two mutants, its operator swapped and the comparison replaced with a constant, and an equality check gets two, the comparison replaced with each constant, except that some comparisons get no constant and have only their operator swapped, `==` and `!=` included, and a loop's condition gets no constant that would keep the loop going (both below). `===` and `!==` are left alone.

The purpose of this operator is to highlight whether your tests see each comparison both true and false, and check the values on either side of it.

A comparison operator can be replaced with any of the others, or the comparison with `true` or `false`, which makes seven mutants of each. Kaminski, Ammann and Offutt showed that three of them are enough: tests that kill those three kill the other four. Each of the four gives the same result as one of the three wherever that one is wrong, so a test that kills that one kills it too. For `a < b`, the three are `a <= b`, which is wrong only where `a == b`; `a != b`, wrong only where `a > b`; and `false`, wrong only where `a < b`. Between them they ask for a test of each of the three ways `a` and `b` can stand. [`RelationalBoundary`](#relational-boundary) gives the first, and this operator the other two. The reversal this operator gave before, `a > b`, is wrong where `a != b` is and where `false` is, giving the same results, and nowhere else, so it tells nothing they don't, and almost any test kills it.

For `a == b`, the paper's three are `a <= b`, `a >= b` and `false`. `<=` and `>=` don't compile where the type is only `Equatable`, and a syntax tree has no types, so an equality check gets both constants instead: `false` is wrong only where `a == b`, and `true` only where `a != b`, so together they ask for a test where the two are equal and one where they differ. The swap this operator gave before, `a != b`, is wrong everywhere, and gives the same result as either constant wherever that one is wrong, so a test that kills either kills it. The pair doesn't cover the paper's `a <= b` and `a >= b`, which also ask which side of `b` an `a` that differs is on.

These are every mutant of `a < b` and `a == b`:

Mutant of `a < b` | Operator | Differs from it when
------------------|----------|---------------------
`a <= b` | [`RelationalBoundary`](#relational-boundary) | `a == b`
`a != b` | `RelationalOperatorReplacement` | `a > b`
`false` | `RelationalOperatorReplacement` | `a < b`

Mutant of `a == b` | Operator | Differs from it when
-------------------|----------|---------------------
`false` | `RelationalOperatorReplacement` | `a == b`
`true` | `RelationalOperatorReplacement` | `a != b`

The constants stand for the comparison's negation too, which is why [`NegateConditional`](#negate-conditional) leaves a condition that is one comparison to this operator, and [`ReplaceBooleanValue`](#replace-boolean-value) a value that is one, under a `!` or not. `!(a < b)` gives the same result as `false` wherever `false` is wrong: both are false where `a < b` is true. So a test that kills `false` kills the negation, which is otherwise wrong where `a >= b` too, and almost any test kills it. And `true`, which `ReplaceBooleanValue` would put in place of `a < b`, gives the same result as `a <= b` where that one is wrong, at `a == b`, and as `a != b` where that one is wrong, so a test that kills either kills it. A floating-point NaN, which the boundary mutant used to leave to the negation, changes none of this: where `a < b` is true, neither is a NaN, and with one, `a != b` gives `true`, as the `true` constant does.

A constant replaces the whole comparison, as the standard library's operators bind: `a + 1 < b` becomes `false`, and `x < y && z` becomes `false && z`. A `try`, `await` or `unsafe` in front goes with it when it covers the comparison alone, as in `try load() < 1`. When it covers more, as in `try load() < 1 && check()` or `try load() > 1 ? a : b`, the comparison gets no constant: the `try` would be left over what may not throw, which warns. Nor does one under `try?`, which can neither go, as what it gives is an optional, nor stay over a literal. A comment beside the comparison stays where it was. The `true` mutant is placed where the comparison starts, the `false` one where it ends, and the swap at the operator, or at the end of the line above for one that starts a line (see [where a changed operator is placed](#where-a-changed-operator-is-placed)), so each has a place, and a switch, of its own, and `--mutant` can name any of them with the operator: `--mutant` also finds `NegateConditional`'s and `ReplaceBooleanValue`'s mutants of the comparison, which start or end where a constant does, so a place alone may name two and be refused with both listed.

Some comparisons get no constant, and their operator is swapped instead, `==` to `!=` and `!=` to `==` too:

* **A comparison that is a statement of its own,** as Nimble's `expect(x) == 1` is. Its value is thrown away, so its operator is an overload with side effects, and a literal in its place would be an unused value that tests nothing. The one statement of a closure, a getter, a function that writes its return type, or a branch of an `if` or `switch` that is a value is that code's value, and gets its constants.
* **A comparison in a sequence the standard library's operators can't fold,** as one with an operator of the project's own precedence, `a <~> b == c`, is. Which part of the sequence is the comparison isn't known.
* **A comparison that holds a closure's only use of its highest `$` argument,** as in `items.filter { $0 > 1 }`. A closure that names no parameters takes as many as the highest `$` argument it uses says, so `items.filter { false }` takes none, which doesn't compile. `items.filter { item in item > 1 }` gets its constant.

A comparison that decides the condition of a `while` or `repeat`-`while`, alone or through `||`, `!` and parentheses, gets no constant that makes that condition always true: `while a <= b` keeps only its swap, `while a != b` and `repeat { ... } while a == b` only `false`, and `while !(a < b)` only its swap. `while true` would run until the time limit and end as a timeout, which the score counts as a survivor, and with several workers is [run again](configuration.md#timeouts-are-run-again). What is left is wrong only where the negation is too, so `NegateConditional` still leaves such a condition to this operator. Through `&&`, or beside another condition after a comma, the rest of the condition can still end the loop, and both constants are kept, as they are in an `if` or `guard`.

Only an operator in an expression is mutated: an operator's declaration, such as `static func < (lhs: Self, rhs: Self) -> Bool`, and a generic constraint, such as `where T == Int`, are not. A `muter:disable` comment that leaves out any of a comparison's mutants leaves out all of them, as it does both of [`ReplaceBooleanValue`](#replace-boolean-value)'s. When the comparison is a whole condition, that brings back the negation [`NegateConditional`](#negate-conditional) otherwise leaves to this operator, unless the comment also leaves out where the condition starts. A comment that [names this operator alone](what-gets-mutated.md#leaving-code-out) always brings it back.

A few of these mutants don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild:

* A comparison that a module declares to give something other than a Bool, as a query builder's `Column("age") >= 18` or a predicate DSL's does. Neither `true` nor `false` is such a value. A statement of its own, as an assertion library's, is left to the swap, as above.
* A swap to `!=` or `==` of a type that declares `<` but isn't `Equatable`.

Some make the compiler warn, which is a build error only [with warnings as errors](getting-started.md#before-a-long-run), as [`ReplaceBooleanValue`](#replace-boolean-value)'s do: a local whose only reader was the comparison, which is now never used; a closure whose only use of a captured name, as `self` in `[weak self]`, was the comparison; and a local `let` that is now `true` or `false`, or a ternary of literals on one, read later by an `if`, `guard`, `while`, `switch` or `?:`, whose other branch the compiler says will never be executed. A literal written as a condition, as `if false`, makes it say nothing.

### Mutating an equality check
```swift
if myValue == 50 {
    // something happens here
}
```

becomes

```swift
if true {
    // something happens here
}
```

and

```swift
if false {
    // something happens here
}
```

### Mutating an ordering comparison
```swift
return count < limit
```

becomes

```swift
return count != limit
```

and

```swift
return false
```

## Relational Boundary
The relational boundary operator, `RelationalBoundary`, will move the boundary of an ordering comparison based on this table:

Original Operator | Changed Operator
------------------|-----------------
`<`|`<=`
`<=`|`<`
`>`|`>=`
`>=`|`>`

The purpose of this operator is to highlight whether your tests check the edge of each comparison. Turning `<` into `<=` changes the result only at the boundary value, so the mutant survives unless some test uses that value. It is the third of Kaminski, Ammann and Offutt's sufficient set for an ordering comparison, beside the relational operator replacement operator's two (see [above](#relational-operator-replacement)). Equality operators have no boundary, so `==` and `!=` are left to the relational operator replacement operator. Each ordering operator gets a mutant from this operator and usually two from that one, so a run has three for most `<`, `<=`, `>` and `>=`. It has two for a comparison which that operator gives [no constant](#relational-operator-replacement), such as `expect(x) < 1`, `while a <= b` or `items.filter { $0 > 1 }`: this operator has no such exceptions.

As with the relational operator replacement operator, only an operator in an expression is mutated: an operator's declaration, such as `static func < (lhs: Self, rhs: Self) -> Bool`, is not.

A report places the mutant at the operator, or at the end of the line above for one that starts a line: see [where a changed operator is placed](#where-a-changed-operator-is-placed).

### Mutating a boundary
```swift
if count < 10 {
    // something happens here
}
```

becomes

```swift
if count <= 10 {
    // something happens here
}
```

## Change Logical Connector
The change logical connector operator will change conditional operators in your code based on this table:

Original Operator | Changed Operator
------------------|-----------------
`&&`|`\|\|`
`\|\|`|`&&`

The purpose of this operator is to highlight how your tests respond to changes in logic. A well-engineered test suite will be able to fail clearly in response to different logical constraints. The two give different values only where one side is true and the other false, so tests that only ever see both true, or both false, can't tell them apart, unless running the right side where the original skips it does something they notice, as in `index < items.count && items[index] > 0`.

Each connector of a chain gets a mutant of its own. No parentheses are added, and `&&` binds tighter than `||`, so the changed connector can take other operands: the second mutant of `a || b || c` is `a || b && c`, which means `a || (b && c)`.

Swapping the `&&` of a loop's condition can make the loop endless: `while isRunning && index < count` becomes `while isRunning || index < count`, which goes on for as long as `isRunning` is true. The mutant is then stopped at its time limit and ends as a timeout, which the score counts as a survivor, whatever the tests check after the loop.

Only `&&` and `||` between two operands are changed. The commas of a condition list, as in `if a, b`, the bitwise `&`, `|` and `^`, a `!`, and `&&` or `||` passed as a function are left alone.

A report places the mutant at the operator, or at the end of the line above for one that starts a line: see [where a changed operator is placed](#where-a-changed-operator-is-placed).

### Mutating a Logical AND
```swift
func isValidPassword(_ text: String, _ repeatedText: String) -> Bool {
    let meetsMinimumLength = text.count >= 8
    let passwordsMatch = repeatedText == text
    return meetsMinimumLength && passwordsMatch
}
```

becomes

```swift
func isValidPassword(_ text: String, _ repeatedText: String) -> Bool {
    let meetsMinimumLength = text.count >= 8
    let passwordsMatch = repeatedText == text
    return meetsMinimumLength || passwordsMatch
}
```

## Remove Side Effects 
The Remove Side Effects operator will remove code it determines is causing a side effect. It will determine your code is causing a side effect based on a few rules:

* A line gives a value to `_`, as `_ = save()` or `let _ = save()`, whether the value is a call's or not, as in `_ = self.view`
* A line is a function call and doesn't save the result of the function call into a named variable or constant (i.e. a line implicitly discards a return result or doesn't produce one), under `try`, `await` or `unsafe` or not. A call that is only a part of the line isn't seen, as in `(save())`, `save()!` or `save() ?? load()`
* A line is in a body: a function's, an initializer's or a deinitializer's, an accessor's, a closure's, a loop's, a `guard`, `do`, `catch`, `if`, `else` or `defer` body, or a `switch` case, but not a file's top level or a `#if` clause
* A line does not contain a call to `print`, `debugPrint`, `dump`, `NSLog`, `os_log`, `fatalError`, `preconditionFailure`, `precondition`, `assert`, `assertionFailure`, `dispatchPrecondition`, `exit`, `_exit`, `abort`, `pthread_exit`, `Task.yield`, `super.init`, `self.init`, to `assertIsolated`, `preconditionIsolated` or `reserveCapacity` on any value, a call that takes or releases a lock, a continuation's `resume`, or a call to any function listed in `muter.conf.yml` under the `excludeCalls` key.
* A line is not the last of code whose end control must never reach: a `guard` body, a function or getter that returns a value, `Never` included, or a `do`, `catch`, `if` or `else` branch, `switch` case or `#if` clause that ends one of those.
* A line is not one whose removal would leave code that doesn't build, as the paragraphs below say: the value of its code, a part of a result builder, or the last line that definite initialization may rely on.

The purpose of this operator is to highlight how your tests respond to the absence of expected side effects.

A call is matched by the name it is called by, not by the line's text. `print` matches `print(…)`, `Swift.print(…)` and `self.print(…)`: the name alone, or after `self.`, `Self.`, `super.` or a capitalised module or type. It matches neither `printer.print(…)` nor `printer.flush()`, and a comment that mentions print plays no part. To match a method of a value, name the value as the code does: `logger.debug` matches `logger.debug(…)`, `self.logger.debug(…)` and `logger?.debug(…)`, as `?` and `!` play no part. A line is kept if any call in it matches, as `items.forEach { print($0) }` is, or if it passes a function that matches by name, as `events.forEach(log)` and `events.forEach(log(_:))` do with `log` in `excludeCalls`.

Output and logging are on the list because a test rarely reads them, and the assertions, `dispatchPrecondition` and the isolation checks among them, because tests rarely take their failing path, so removing one nearly always survives. `exit`, `_exit`, `abort` and `pthread_exit` never return, so one can be what ends code that control must not fall out of. `Task.yield()` only lets other tasks run, and `reserveCapacity(_:)` only saves reallocations, so removing either changes nothing a test can see. An initializer that delegates must call `super.init` or `self.init`. `assertIsolated`, `preconditionIsolated` and `reserveCapacity` are matched on any value, as in `executor.assertIsolated()` and `items.reserveCapacity(10)`, the rest only as the paragraph above says.

A case that a removal leaves empty gets `do {}`, which does nothing, as `break` would, and unlike `break` builds in a result builder too.

The one line of a closure whose return type isn't written or isn't `Void`, of a getter, or of a function that returns a value, is kept, as it may be that code's value: `transform($0)` is `items.map { transform($0) }`'s, and `items.map { }` doesn't compile. So the one line of `items.forEach { reset($0) }` is kept too, as the closure's type can't be told from the code. A branch of an `if` or `switch` that is a value, as in `let size = switch kind { … }`, or that is the one line of such code, loses no line at all, even one before a `throw`: the mutant's switch around a branch's lines makes an `if` statement of it, which has no value. Such an `if` or `switch` has an `else` all the way down, and each of its branches is one line or ends in `throw`; one with a branch of several lines that doesn't is a statement, and its branches lose their calls.

In code that may be a result builder's, a line that makes a value of a type, as `Text("a")`, `Text("a").bold()`, `WindowGroup { … }` or `CharacterClass.anyOf(",;")`, is a part of the builder's value, not a side effect, and is kept: a call of a type, of a module's type, or of a type's member, but not a method of a value a type holds, as `NotificationCenter.default.post(…)`. `Task { … }` is still removed. Code that may be a builder's has no `return` of a value, and is a closure whose type isn't written, a getter or function marked `@…Builder` or of a `some` type, or any other closure, getter or function that gives a value. Without a `return`, Swift takes several lines for a value other than `Void` only in a builder, or in code that never returns, so that finds a builder whatever its attribute is called, and one that a protocol's requirement or a closure's parameter gives, even in another file. Code that never returns is told apart by its last line, when that is a `throw`, `fatalError`, `preconditionFailure`, `exit`, `_exit`, `abort` or `pthread_exit`, or an `if` or `switch` whose branches all end in one; by a line that no builder takes: a `while` or `repeat` loop, a `guard`, a `defer`, a `do` with a `catch`, or a `return` of nothing; or by the type `Never`. Code that ends in a project's own function that never returns, such as `usage()`, is taken for a builder's, as is code whose type is another name for `Void`. Nothing is removed from a builder that takes no `if`, where no mutant's switch builds: a body of type `some Scene`, `some Widget` or `some RegexComponent`, one marked `@SceneBuilder`, `@WidgetBundleBuilder`, `@AppShortcutsBuilder` or `@RegexComponentBuilder`, an `appShortcuts` getter, a closure passed to a RegexBuilder type such as `Regex`, `Capture` or `OneOrMore`, or to `wholeMatch`, `firstMatch` and the other string methods that take one but `contains`, `split` and `starts`, and a `Group` among such a builder's parts. Another builder without `buildEither`, such as a project's own, fails the build when a removal there is switched, and the build then leaves the mutant out (see [Mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile)).

A call that never returns can also be what definite initialization relies on: in `let data: Data` followed by `do { data = try load() } catch { die() }`, removing `die()` leaves `data` unset where it's used. So the last line of an `if` or `else` body, a case, a `do` or a `catch` body is kept in an initializer, or after a variable or constant declared without a value in the code around it, and so is an initializer's own last line, which may be `usage()` after an `if` that sets a property and returns.

Only a call that never returns can end a `guard` body or a function that returns a value, such as a project's own `usage()`, which the list can't name. Removing it leaves a body that falls through, which doesn't compile, and fails the build that every mutant shares. So the last line is kept, but for a declaration of a local function or type after it, and the lines before it are still removed, but for one that makes a value of a type where the code may be a builder's, as above. A `#if` after it is skipped too, as it may end the code in one build and not in another: on macOS, `#if os(Linux) flush() #endif` after `usage()` holds nothing. That holds for a getter, a closure that returns a value, as its written return type, a variable's function type, a call where it's written for its value, or a `return` of a value in it says, and a `do`, `catch`, `if` or `else` branch, `switch` case or `#if` clause that ends any of those. A result builder's body is the exception, as each of its lines is a part of its value. It's taken to be one when its function, property or subscript is marked with an attribute whose name ends in `Builder`, or is of a `some` type, as a protocol makes `View`'s `body` and `ViewModifier`'s `body(content:)` builders without a mark. A function of a `some` type that isn't a builder is still safe: its body is one line, which is kept, or has a `return` of a value, and then it isn't taken for a builder. Two such lines are still removed, and the build then leaves them out (see [Mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile)): one that ends a closure whose code doesn't say it returns a value, though where it's passed does, and one that ends a `repeat` body that ends such code.

The lock calls are those on a variable, property or parameter of the file that holds a `DispatchSemaphore`, `DispatchGroup`, `NSLock`, `NSRecursiveLock`, `NSCondition`, `NSConditionLock` or `OSAllocatedUnfairLock`, made by its initializer or declared with its type, optional or generic, wherever in the file it's declared, and called, or passed by name, as `group.leave` is to `queue.async(execute:)` (only a method that takes, releases or waits for the lock counts then, so passing `lock.name` doesn't), alone or after `self.`, `Self.` or its type; and calls to `os_unfair_lock_lock`, `os_unfair_lock_trylock`, `os_unfair_lock_unlock`, `pthread_mutex_lock`, `pthread_mutex_trylock`, `pthread_mutex_unlock`, the `pthread_rwlock_` functions that take or release a read-write lock, and `pthread_cond_wait`, `pthread_cond_timedwait`, `pthread_cond_signal` and `pthread_cond_broadcast`. Removing one can leave a later call waiting for good, which ends as a timeout. So can removing a continuation's `resume`, which leaves the task that awaits it suspended: `resume` on a value with `continuation` in its name, in any case, as `continuation.resume(returning: value)` and `self.pendingContinuation?.resume()` are. A continuation is known only by its name, so `task.resume()` is still removed. `withLock` isn't one: removing it removes the work in it, but leaves no lock taken, which is why `Mutex`, used only through it, isn't on the list either. Locks are known by name, so a call on another value of the same name in the file is kept too, and a lock declared in another file isn't known.

Removing a line from a `while` or `repeat` body can make the loop endless, as removing `directories.removeLast()` from `while !directories.isEmpty` does. The mutant is then stopped at its time limit and ends as a timeout, which the score counts as a survivor, unless the log already shows a failed test or a crash. These mutants are kept, as there's no telling them from the rest: on SwiftProjectLint, 5 of the 36 in such bodies timed out, while a rule that skips a call whose receiver is in the loop's condition would have caught at most 3 of those 5 and dropped 10 others, 8 of which tests killed.

Removing from every body, and under `try` and `await`, took the operator from 940 mutants to 1,702 on SwiftProjectLint at `76fcfca9`, 81% more. Calls under `try` and `await` added 5, the calls of a function body that holds a loop, `guard` or `do` 242, initializers 4, closures 13, `if` and `else` branches 465, `switch` cases 30 and `defer` bodies 3; deinitializers, accessors and `catch` bodies added none there. All 1,702 build together. Of the 762 new ones, 653 were killed (86%, 12 of them by a crash), 104 survived, and 5 timed out, each again when run a second time: 3 in closures and 2 in `defer` bodies, each removing a call that another task waits for, as `batch.workerFinished()` is.

### Mutating an explicitly discarded return result

```swift
func initialize() {
    _ = self.view
    view.results = self.results
}
```

becomes

```swift
func initialize() {
    view.results = self.results
}
```


### Mutating a void function call

```swift
func update(email: String, for userId: String) {
    var userRecord = record(for: userId)
    userRecord.email = email
    database.persist(userRecord)
}
```

becomes

```swift
func update(email: String, for userId: String) {
    var userRecord = record(for: userId)
    userRecord.email = email
}
```

## Swap Ternary

The Swap Ternary operator will swap ternary operators in your code based on this table:

| Original Operator                             | Changed Operator                              |
| --------------------------------------------- | --------------------------------------------- |
| `<condition> ? <expression1> : <expression2>` | `<condition> ? <expression2> : <expression1>` |

The purpose of this operator is to highlight how your tests respond to changes in logic. A well-engineered test suite will be able to fail clearly in response to different logical constraints.

Each link of a chain gets a mutant of its own: `a ? b : c ? d : e` gets `a ? c ? d : e : b` and `a ? b : c ? e : d`. So does a ternary inside another's first branch, as in `a ? b ? c : d : e`. The first link's mutant is reported where the expression ends, as a lone ternary's is, and a later link's at its `?`.

The swap puts the first branch at the end, in parentheses where it might not be read as a branch there: `a ? x = 1 : run()` gets `a ? run() : (x = 1)`, as the assignment would otherwise assign to the whole ternary. A branch that ends in a `}`, as a trailing closure does, gets them too, as before a `guard`'s `else` that closure would be read as the guard's body. So does one with an operator your project declares, as in `a ? 1 |> f : x`.

Where such an operator follows the ternary, the mutant negates the condition instead, which chooses the other branch as a swap does: `a ? 1 : 2 |> f` gets `!(a) ? 1 : 2 |> f`. The operator may take the whole ternary or only the `2`, depending on its precedence, which isn't in the expression, and moving the wrong one doesn't compile.

Some ternaries are left alone:

* **One whose two branches are the same code,** as in `c ? x : x`, whatever their spacing or comments. No test could tell the mutant from the original. `c ? x : x ** 2`, with an operator your project declares, gets one, as that operator may be part of the second branch.
* **One followed by an operator your project declares, whose condition can't be negated on its own:** it holds such an operator too, as in `x |> a ? 1 : 2 |> f`, or it ends in an `#endif`.
* **One with an `as` cast among the terms of its expression,** as in `a ? 1 : 2 as Int`, or in its condition, as in `a as! Bool ? 1 : 2`. A cast in parentheses or in the first branch doesn't count, nor does an `is`.
* **One followed by an assignment in the same expression,** as an assignment binds more loosely than `?:`.

## Negate Conditional

The negate conditional operator, `NegateConditional`, will wrap each expression condition of an `if`, `guard` or `while` in `!( )`. Each condition of a list gets a mutant of its own: `if a, b` gets `if !(a), b` and `if a, !(b)`.

The purpose of this operator is to highlight whether your tests tell the two branches apart. Unlike the relational operator replacement operator, it covers conditions with no comparison in them, such as `if isValid`, and it treats a condition as a whole, so `if isValid && !isEmpty` becomes `if !(isValid && !isEmpty)`.

Some conditions are left alone:

* **Conditions that aren't expressions:** `if let`, `case` and `#available`. An expression beside one in the list still gets its mutant, so `if let value, value.isReady` becomes `if let value, !(value.isReady)`.
* **The literals `true` and `false`,** inside any parentheses, `!`, `try`, `await` and `unsafe`. To the compiler `while true` never ends, so a function can end without a `return` after it. Negated, the loop can end, and the function no longer compiles.
* **A condition that is one comparison, `==`, `!=`, `<`, `<=`, `>` or `>=`, inside any parentheses, `!`, `try`, `await` and `unsafe`, while `RelationalOperatorReplacement` is on and gives it a constant,** as in `if a % 2 == 0`, `if !(a != b)` or `if try (a < b)`. `!(a % 2 == 0)` gives the same wrong result as that operator's `true` or `false` wherever the constant is wrong, and almost any test kills it elsewhere, so a test that kills the constant kills it too (see [Relational Operator Replacement](#relational-operator-replacement)). In a `while` condition, where that operator leaves out the constant that would keep the loop going, what it keeps is wrong only where the negation is too. `a == b && c` isn't one, and nor is a comparison that operator gives no constant, as `$0 > 1` in a closure that uses no `$` argument anywhere else, or one whose mutants a `muter:disable` comment leaves out while it doesn't reach where the condition starts, as then nothing stands for the negation. `===` and `!==` are negated, as no other operator changes them. `--mutant` still finds such a mutant that a run without that operator reported.
* **`#_hasSymbol`,** which can only be a condition itself, and a condition that ends in `#endif`, which nothing can follow on its line.

The condition of `repeat`-`while`, a ternary, and the `where` of a `case` or a `for` loop aren't mutated.

A negated `while` condition can loop forever. The mutant is then stopped at its time limit and ends as a timeout, which the score counts as a survivor, unless the log already shows a failed test or a crash. With several workers it is [run again](configuration.md#timeouts-are-run-again), at the cost of a second limit.

A few negated conditions don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild:

* A condition the compiler works out, as in `let running = true; while running { ... }` with no code after the loop. Only the literals are recognized.
* A condition whose type came from `if`, when the module declares a `!` of its own: `if .random()` can then be ambiguous.

### Mutating a condition
```swift
if isValid && !isEmpty {
    // something happens here
}
```

becomes

```swift
if !(isValid && !isEmpty) {
    // something happens here
}
```

## Change Arithmetic Operator

The `ChangeArithmeticOperator` operator will change arithmetic operators in your code based on this table:

Original Operator | Changed Operator
------------------|-----------------
`+`|`-`
`-`|`+`
`*`|`/`
`/`|`*`
`%`|`*`

Their assignment forms, `+=`, `-=`, `*=`, `/=` and `%=`, change in the same way.

The purpose of this operator is to highlight whether your tests check the value a calculation gives.

Only an operator in an expression is mutated: not an operator's declaration, nor `+` passed as a function in `reduce(0, +)`. The wrapping operators, such as `&+`, a prefix `-` and the shifts aren't mutated, nor are their assignment forms, such as `&+=` and `<<=`.

`+` and `+=` get a mutant only with a sign that their operands are numbers, as they also join strings and arrays, which `-` can't take apart, and a syntax tree has no types. On SwiftProjectLint, a mutant for every `+` failed to compile often enough to reach a run's limit of failed builds, which stops the run. The sign can be, in the same run of arithmetic:

* A numeric literal, as in `index + 1` or `count += 1`.
* A name that counts something: `items.count`, `count` or `lineCount`.
* A negative number, as in `a + -b`.
* An arithmetic operator other than `+` and `+=`, as in `a * b + c` or `a - b + c`.
* An operator that only integers take, on their bits or wrapping on overflow, or its assignment form, as in `total += 1 << n`, `a + b & mask`, `a + ~b` or `a + b &* c`.
* Any of these in parentheses, force-unwrapped, or after `try`, `await` or `unsafe`, as in `lineCount! + a` or `a + (try 1)`.
* A calculation in parentheses that holds one of these, if all of it is arithmetic, as in `a + (b * c)` or `a + (b + 1)`.

Any other operator, as `==` or `??`, an assignment, a cast or a ternary ends the run, so the `1` of `a + b == 1` is no sign, nor is the `1` of `"item" + (n == 1 ? "" : "s")`. As `+=` takes all that follows, what follows it is a sign only if the run reaches the end. So `price + tax` isn't mutated, though `price - tax` is.

Some other operators are left alone:

* **One that changes nothing:** `x + 0`, `x - 0`, `x * 1`, `x / 1`, `x * -1`, `x / -1`, and their assignment forms, whose mutants give the same value. `0 + x` and `1 * x` are mutated, as `0 - x` and `1 / x` differ. So is an operator that takes more than the literal: an assignment, as in `x *= 1 + y`, and a `*` or `/` before a shift, which binds tighter, as `x * 1 << n` is `x * (1 << n)`.
* **`x * 0` with an integer literal,** as dividing an integer by a literal zero doesn't compile. That is so for a `Double` too, as the code doesn't show its type. `x * 0.0` is mutated.
* **One in a run with a string or array literal,** as in `"Total: " + count` or `dir / name + ".swift"`, as those aren't numbers. It counts in parentheses too, where it is part of the value they give: in arithmetic, as in `dir / (name + ".swift")`, on either side of a `??`, as in `dir / (name ?? "x")`, or in a ternary's branch, as in `dir / (isMain ? "main" : name)`. So does a cast to `String` or an array, as in `dir / (value as! String)`. None of these count in parentheses that also hold an operator your project declares, as what it gives isn't known. A literal inside a call or a ternary's condition doesn't count, so the `+` of `g("a") + 1` is mutated.
* **A `*` with a comment right after it,** as in `a */* why */ b`, which as `/` would start a line comment.

A few of these mutants don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild:

* A `*` of values that have no `/`, such as a `Numeric` generic, and a type's own `/`, such as a path's.
* A `+` whose sign misleads, as in `name + displayCount` between two strings.
* A `-` that takes values `+` can't, as `a - b` between two `ContinuousClock.Instant`s.
* Literals that overflow once changed, as in `let a: UInt = 1 + 2`, and a bound pushed past itself, as `Int.max - 1` becoming `Int.max + 1` or `Int.max / 2` becoming `Int.max * 2`.

A mutant that compiles can stop the tests instead: subtracting can overflow, and dividing can divide by zero. Either crash counts as killing the mutant.

A report places the mutant at the operator, also when that starts a line, unlike the other operators that change one: see [where a changed operator is placed](#where-a-changed-operator-is-placed).

### Mutating a calculation
```swift
let next = index + 1
```

becomes

```swift
let next = index - 1
```

## Flip Boolean Literal

The flip boolean literal operator, `FlipBooleanLiteral`, will turn `true` into `false` and `false` into `true`. It flips every literal but those left alone below, so not only a value, an argument, a default argument or a `return`, but also an operand, as in `a ?? true`, `a == true` or `!false`, a ternary's condition, as in `true ? a : b`, a `switch`'s subject, as in `switch true`, and each element of an array, as in `[true, false]`, which gives two mutants.

The purpose of this operator is to highlight whether your tests check the values your code gives and is given.

Some literals are left alone:

* **A literal that is a whole condition, or a whole clause of one,** as in `while true`, `if true`, `repeat { ... } while true`, `guard true else { return }`, `_ = if true { 1 } else { 2 }` or `if a, true`, with or without parentheses or a `try`, `await` or `unsafe` in front. To the compiler `while true` never ends and `if true` is always taken, so the code after them can go without a `return` or a value it needs. Flipped, it no longer compiles. Nor does such a literal test anything: `if a, true` runs as `if a` does.
* **A literal in a pattern,** as in `case true:`, `case (true, _):`, `case .on(false):`, `if case true = value` or `for case true in values`. Flipping one in a `switch` with no `default` usually leaves it not exhaustive. The others are left alone too, though most would compile. What a `case` runs, its `where` clause, what a pattern is matched against, as in `if case true = check(false)`, and a closure in a pattern are mutated.

A few flipped literals don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild and sometimes of the function's other mutants: one the compiler sees through to treat a loop as endless or a branch as always taken, as in `while !false`, `if !false` or `let running = true; while running {}`.

`x == true` gets a mutant here, `x == false`, and two from `RelationalOperatorReplacement`, `true` and `false`; no two of them give the same results.

A report places the mutant at the literal, on its own line, and leaves a comment beside it out of the change.

### Mutating a literal
```swift
return true
```

becomes

```swift
return false
```

## Replace Boolean Value

The replace boolean value operator, `ReplaceBooleanValue`, will replace a Bool value with `true`, and in a second mutant with `false`, as PIT's `TRUE_RETURNS` and `FALSE_RETURNS` do.

The purpose of this operator is to highlight whether your tests see a value both true and false. A value such as `return items.isEmpty`, `var isReady: Bool { flag }` or `let hidden = !visible` holds no comparison, `&&` or literal, so no other operator mutates it. A test that sees the value only when it is true kills the `false` mutant and lets the `true` one survive. The pair also stands for the value's negation: a test that tells `true` from `false` tells the value from its opposite.

A value is:

* **What a body returns:** the value of a `return`, or the one expression of a body that returns it, in a function, a getter of a computed property, a `get` accessor, a subscript, or a closure whose signature writes its return type, as in `{ (item) -> Bool in item.isReady }`.
* **The initial value of a `let` or `var` of one name,** in a function, or as a stored property, a `static` or a global. A stored property's, a `static`'s and a global's value are switched in the value itself, as other operators' mutants there are (see [Mutants outside function bodies](what-gets-mutated.md#mutants-outside-function-bodies)).

A syntax tree has no types, so a value counts when the code shows it is a Bool:

* **Its type is written as `Bool`,** or `Swift.Bool`: the return type of what returns it, or the binding's annotation, as in `let ok: Bool = check()`. `Bool?`, `some`, a typealias and a generic parameter are other types to the tree, so `func f() -> Bool? { flag }` gets no mutant, and nor does `let empty = items.isEmpty`.
* **The last thing it works out is a comparison** (`==`, `!=`, `<`, `<=`, `>`, `>=`, `===` or `!==`), **`&&`, `||` or a prefix `!`,** inside any parentheses, `try`, `try!`, `await` and `unsafe`, when no type is written, or the type written is `Bool` or an optional `Bool` (`Bool?`, `Bool!`, `Optional<Bool>`). A value under any other written type, as in `func f() -> SQLExpression { a == b }`, `-> Int` or `var x: Binding<Bool> { !$y }`, gets no mutant, as its operator is an overload that gives that type. The tree isn't folded, so that takes the operators' precedence: `a + 1 < b` counts, and `a < b ? c : d` and `flag ?? (a < b)` don't. An operator the standard library doesn't declare, whose precedence isn't known, doesn't count, though a type written as `Bool` still does.

Some values are left alone:

* **A comparison, while `RelationalOperatorReplacement` is on and gives it a constant,** as in `return a < b` or `let same = a == b`. That operator replaces the comparison with `true` and `false` when it is `==` or `!=`, and with one of them when it orders, beside a swap and [`RelationalBoundary`](#relational-boundary)'s mutant that are wrong wherever the other constant would be (see [Relational Operator Replacement](#relational-operator-replacement)). A comparison under a `!`, as in `return !(a < b)`, is left to it too, as `NegateConditional`'s condition is: a `!` only swaps which of the pair is wrong where, so the same mutants stand for it. For `!(a < b)`, `true` is that operator's `!(false)`, and `false` is wrong wherever `true` would be for `a < b`. `&&`, `||`, `===` and `!==` stay this operator's, and so do a `!` of anything else but a constant made from a literal (below), as in `!visible` or `!(a < b && c)`, a comparison under `&&` or `||`, and one whose mutants a `muter:disable` comment leaves out while it doesn't reach where the value starts or ends. `--mutant` still finds such a mutant that a run without that operator reported.
* **The literal a `??` falls back on,** as `false` for `return b() ?? false`, inside any parentheses, `try` and `unsafe`, while [`ReplaceNilCoalescing`](#replace-nil-coalescing) is on and mutates that `??`, as its mutant is the same code. For `return b() ?? Bool()` or `b() ?? !true`, that is `false` too, as `Bool()` and `!true` give the same. The other literal, `true`, is kept, and `--mutant` still finds this one. A `??` that operator leaves alone, as in `return try load() ?? false`, keeps both.
* **A literal,** as in `return true`, inside any parentheses, `try`, `await` and `unsafe`, which `FlipBooleanLiteral` flips. **A constant made from one** too, as `!true`, `Bool(false)` or `.init(true)`: flipping the literal inside does what one of the pair would, and the other would change nothing, so no test could kill it.
* **The `false` for a value that is `false` already without holding a literal:** `Bool()`, `Bool.init()`, or `.init()` where the type written is `Bool`, inside the same. Such a value gets only the `true` mutant, which no other operator makes, and `!Bool()` gets only the `false` one.
* **An `if` or `switch` expression, and its branches:** neither the whole expression nor a branch's value is replaced, though a `return` inside an `if` or `switch` statement still is.
* **An expression that a `#if` clause returns without a `return`,** though what a `return` in a clause gives is replaced.
* **What a closure that doesn't write its return type returns,** as in `items.filter { $0.isReady }`. Such closures are mostly predicates passed to `filter`, `sorted` or `contains`, and each would add a pair. A `return` in one is the closure's, even inside a function that returns `Bool`.
* **`if let`, `guard let` and `case let`, a tuple's names, `_`, an assignment** such as `isReady = a < b`, and a default argument.
* **A value under `try?`,** which makes an optional: `true` in its place would no longer be one.
* **What returns nothing:** an initializer's `return nil`, a setter and an observer such as `didSet`.

The `true` mutant is placed where the value starts, and the `false` one where it ends, so each has a place, and a switch, of its own, and `--mutant` can name either with the operator: under `--mutant`, `RelationalOperatorReplacement`'s constants of a comparison value start and end at the same places, so a place alone may name two and be refused with both listed.

A few of these mutants don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild: an operator with no type written that a module declares to give something other than a Bool, as a query builder's `!` that gives a filter does in `static let isActive = !Column("deleted")`. Neither `true` nor `false` is such a value. A stored property's, a `static`'s or a global's value is switched as an `if` expression, so the build error is blamed on its whole switch, which also leaves out the other operators' mutants of that value.

Some make the compiler warn, which is a build error only [with warnings as errors](getting-started.md#before-a-long-run): a local whose only reader was the replaced value, as `first` in `let first = items.first; return isValid(first)`, which is now never used, as Swift warns of a `let` or `var` that is initialized and never read; and a local `let` that is now `true` or `false`, read later by an `if`, `guard`, `while` or `?:`, whose other branch the compiler says will never be executed.

A mutant that compiles can loop forever, as a `false` that a loop waits on to be `true` does, and is then stopped at its time limit and ends as a timeout. One that sends recursion down the branch that doesn't stop crashes, which counts as killing it.

### Mutating a value
```swift
var isIdle: Bool {
    queue.isEmpty
}
```

becomes

```swift
var isIdle: Bool {
    true
}
```

and

```swift
var isIdle: Bool {
    false
}
```

## Replace Return Value

The replace return value operator, `ReplaceReturnValue`, will replace what a body returns with an empty value of its written return type, as PIT's `EMPTY_RETURNS`, `NULL_RETURNS` and `PRIMITIVE_RETURNS` do.

The purpose of this operator is to highlight whether your tests check what your code returns. A test that calls a function but never looks at what comes back, or only ever gets an empty value, lets the mutant survive. Each value gets one mutant.

A value is what a body returns, the same as [`ReplaceBooleanValue`](#replace-boolean-value)'s returns: the value of a `return`, or the one expression of a body that returns it, in a function, a getter of a computed property, a `get` accessor, a subscript, or a closure whose signature writes its return type, as in `{ (item) -> [Int] in item.children }`. A `let` or `var`'s initial value is not one.

A syntax tree has no types, so the empty value comes from the return type as it's written, in parentheses or not, and `Swift.` may name the module:

Written return type | Replaced with
--------------------|--------------
`T?`, `T!`, `Optional<T>` | `nil`
`[T]`, `Array<T>`, `Set<T>` | `[]`
`[K: V]`, `Dictionary<K, V>` | `[:]`
`String`, `Substring` | `""`
`Int`, `Int8`, `Int16`, `Int32`, `Int64`, `UInt`, `UInt8`, `UInt16`, `UInt32`, `UInt64`, `Double`, `Float`, `CGFloat` | `0`

An optional gets `nil` alone, whatever it wraps, so `-> [Int]?` and `-> Int?` get `nil`, not `[]` or `0`. `[[String: Int]]` is an array and `[String: [Int]]` a dictionary. A type with a `some` anywhere in it, as `[some Shape]` or `(some Shape)?`, gets no mutant, as Swift infers the opaque type from each value returned and can't from an empty one. Any other type gets no mutant either: `Bool`, which is `ReplaceBooleanValue`'s; a `some` or `any` type; a typealias, as `-> Count` for `typealias Count = Int`; a generic parameter; a tuple, a function type, and any other name.

Some values are left alone:

* **A value that already is the empty one,** whose mutant would change nothing: `nil`, `.none` or `Optional.none` for an optional, `[]`, `[:]`, an empty string literal of any kind, and a number literal whose value is zero, as `0`, `0.0` or `0x0`, inside any parentheses, `try`, `await` and `unsafe`. `.zero`, or a number type's own, as `Double.zero`, is left alone too, and so is a call with no arguments of the initializer of one of the types above, as `[Int]()`, `Set()`, `String()` or `.init()`. For an optional, `.zero` and `.init()` are replaced, as they are the wrapped type's and not `nil`. Another type's zero, as `Row.zero`, is replaced as well, as it may be anything.
* **An `if` or `switch` expression, and its branches:** neither the whole expression nor a branch's value is replaced, though a `return` inside an `if` or `switch` statement still is.
* **An expression that a `#if` clause returns without a `return`,** though what a `return` in a clause gives is replaced.
* **What a closure that doesn't write its return type returns,** as in `items.map { $0.name }`. A `return` in one is the closure's, even inside a function whose return type has an empty value.
* **A value under `try?`,** as `ReplaceBooleanValue` leaves it, though `nil` in its place would compile.
* **A `??` whose fallback already is the empty value,** as `return n() ?? 0`, inside any parentheses, `try` and `unsafe`, while [`ReplaceNilCoalescing`](#replace-nil-coalescing) is on and mutates that `??`, as its mutant is the same code. `--mutant` still finds this one.
* **What returns nothing:** an initializer's `return nil`, a setter and an observer such as `didSet`.
* **A name the file declares,** as a type, a protocol, a typealias, an associated type or a generic parameter, as `struct Int` or `func pick<String>(_ value: String) -> String`. That name means the file's own type there, which may not take the empty value. `Swift.Int`, `[T]` and `T?` still name the standard library's. A type of that name declared in another file of the module isn't seen, and its mutants don't compile where it can't take the empty value.
* **The one expression of a body a result builder may build.** A builder would take the empty value as a component, as `buildExpression` takes each of its body's expressions, and it may not build one. The tree can't tell which attribute is a builder, so a function, property, subscript or accessor with any attribute but those known not to be one, such as `@inlinable`, `@discardableResult`, `@available`, `@objc` or `@MainActor`, is left alone, and so is one with any attribute in a `#if`. A project's own global actor, as `@DatabaseActor`, counts as such an attribute too, though the mutant would compile. Also left alone are a closure passed to a call, whose parameter may be declared with a builder in another file, and a member named as one of the file's protocols' requirements with such an attribute, in a `#if` or not, as Swift gives the member that meets a requirement its builder. A `return` turns a builder off, so a value it gives is replaced. A protocol with such a requirement declared in another file isn't seen, and the mutants of its members don't compile where the builder can't take the empty value.
* **A closure's value with a `try` or `await` in it,** outside any closure nested in it. Without it, the closure may no longer throw or wait, and a call it is passed to that rethrows, as `map` does, leaves its own `try` over nothing that throws, which the compiler warns of: a stored property's, a `static`'s or a global's value is switched whole, so its copy with the mutant holds that call. A function's own `try` is fine, as a function written to throw that doesn't gets no warning.

The mutant is placed where the value starts. A comment beside the value stays where it was, and `return(items)` becomes `return []`, with a space.

A few of these mutants don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild: a return type named after a type the module declares in another file, and a member that a protocol in another file gives a result builder, both above.

Some make the compiler warn, which is a build error only [with warnings as errors](getting-started.md#before-a-long-run), as [`ReplaceBooleanValue`](#replace-boolean-value)'s do: a local whose only reader was the replaced value, as `result` in `let result = items.sorted(); return result`, which is now never used, as Swift warns of a `let` or `var` that is initialized and never read; and a closure whose only use of a captured name, as `self` in `[weak self]`, was the value.

A mutant that compiles can loop forever, as an empty array that a loop calls the function again for does, and is then stopped at its time limit and ends as a timeout.

### Mutating a return value
```swift
func readyItems() -> [Item] {
    return items.filter { $0.isReady }
}
```

becomes

```swift
func readyItems() -> [Item] {
    return []
}
```

## Replace Nil Coalescing

The replace nil coalescing operator, `ReplaceNilCoalescing`, will replace a nil-coalescing expression, `a ?? b`, with its fallback, `b`, so the code always takes the value on the right.

The purpose of this operator is to highlight whether your tests notice the value on the left. The mutant survives unless some test gives the left side a value that differs from the fallback, and checks what comes of it. A test that only ever leaves it nil can't tell `a ?? b` from `b`. Each `??` gets one mutant. A chain gets one for each link: `a ?? b ?? c` becomes `b ?? c` and `a ?? c`, as `??` groups to the right.

The expression that is replaced comes from the standard operators' precedence, so `x ?? 0 + 1 < 5` becomes `0 + 1 < 5`, and `a < b ?? c` becomes `a < c`. A sequence with any operator that isn't Swift's own, from the project or a package, gets no mutant, as only the standard operators' precedence is known, even where the same file declares the operator with its precedence. Nor does one with a SIMD operator, such as `.==`, which the table of standard operators leaves out. An operator inside parentheses or an argument isn't in the sequence, so `a ?? (b +++ c)` is replaced. `??=` isn't replaced either. A `try`, `try?`, `try!`, `await` or `unsafe` written before the expression stays, so `try cached() ?? load()` becomes `try load()`.

Some expressions are left alone, mostly as their mutants wouldn't compile, or would change a type or make the compiler warn:

* **A fallback that takes its type from where it is, when the expression is the whole value of a place that gives it none.** Such a fallback is `nil`, a number, string or regex literal, an array or dictionary literal, a closure, an implicit member such as `.zero` or `.init()`, operators between such terms, as `0 + 1`, a ternary whose branches are all such, as `on ? .zero : .unit`, or a tuple with one in it, inside any parentheses, `try`, `try?`, `unsafe` and prefix operators such as `-`, so `let config = cached ?? (try? .load())` is left alone. The places are a `let` or `var` of one name with no type written, in a function, or as a stored property, a `static` or a global; an `if let`, `guard let` or `while let` with no type written; a capture list's `[y = x ?? 0]`; what a `for` loop with no type written goes over; all inside any parentheses, `try` and `await`. More places count only for a fallback with no type of its own: `nil`, an implicit member, a prefix operator on one, as `-.infinity`, a closure, an array literal with only such elements, as `[]` or `[.zero]`, a dictionary literal whose keys, or whose values, are all such, a ternary whose branches are all such, or a tuple with one in it, as a number or string literal is an `Int`, a `Double` or a `String` there: a member's or a subscript's base, as in `(x ?? []).sorted()`, where nothing may say what `[]` holds; a `switch`'s subject, as in `switch mode ?? .fast`; an `if case`, `guard case` or `while case` whose pattern names no type, as `.fast` where `Mode.fast` names one; a `let` or `var` of more than one name, as `let (one, two) = pair ?? (nil, nil)`, or of `_`; and what a closure that writes no return type gives, as its one expression or in a `return`, as in `items.flatMap { item in item.names ?? [] }`, whose type comes from it. The code doesn't show which of those would compile, so they're all left alone, as `(x ?? []).isEmpty` is, whose mutant would. `(name ?? "").isEmpty` is replaced. A regex literal has a type of its own, but is left alone with the other literals. `let y = x ?? 0` as `let y = 0` makes `y` an `Int`, whatever `x` held, and `let y = nil` doesn't compile. One branch with a type gives it to the others, so `let y = x ?? (on ? .zero : size)` is replaced. In the places that count only for a fallback with no type, one element with a type does so too, as in `(x ?? [.zero, size]).count`; in a `let` and the places before them, an array or dictionary literal is left alone, whatever it holds. `true`, `false`, comparisons, `&&` and `||` always give Bools, so they're replaced. Nearly everywhere else the place gives the type, and the expression is replaced: `let y: Double = x ?? 0`, an argument, a `return`, an operand, a default argument. The expression may also be only a part of the value of one of these places: a ternary's branch, as in `let one = isOn ? mode ?? .fast : .slow`, or an element of an array, a dictionary or a tuple, as in `[mode ?? .fast]`. Then it is left alone only when nothing may give it a type, as a mutant left out that would have compiled is lost, and one that doesn't is only a build error. So its fallback must have no type of its own, and not be a closure, as `{}` compiles alone. No other branch or element may give it one: `[mode ?? .fast, other]` is replaced. And a member's or a subscript's base, as in `[mode ?? .fast, .slow].contains(other)`, and what a closure gives, don't count for a part. An empty `[]` is left alone too, though `let (names, count) = ([], 1)` compiles, with `names` an array of `Any`, where nothing needs its element type.
* **A `try` or `await` that would cover nothing it is for.** `try load() ?? 0` as `try 0` makes the compiler warn that nothing in the `try` throws, so the expression gets no mutant unless a call, subscript, macro or member with a base is left under the `try`, `try?`, `try!` or `unsafe`. The fallback is in the `??`'s autoclosure, which can't wait, so under an `await` it doesn't count: `await load() ?? backup()` gets no mutant, and `await total(of: peek() ?? 0)` becomes `await total(of: 0)`.
* **A fallback that is what the expression is assigned to,** as a merge keeps what it had with `one = other.one ?? one`, whose `one = one` doesn't compile: Swift won't assign a variable to itself, nor `self.one` to `self.one`, inside any parentheses, `try` and `unsafe`. Only those two shapes, written alike on both sides, count. `self.one = other.one ?? one` is replaced, as `one` may be a parameter that hides the property, and so are `b.v = c.v ?? b.v`, `self.a.b = x ?? self.a.b` and a subscript, which may be assigned to themselves; where they can't, the mutant is a build error.
* **The only use of a closure's highest `$` argument,** as in `items.map { $0.nick ?? fallback }`, which as `{ fallback }` takes no argument where one is passed.
* **Every `??` in a file that declares a `??` of its own,** as an overload on a binding or a query type, as any of them may be that overload, whose fallback needn't be what it gives.

When the expression is the whole of a value that [`ReplaceReturnValue`](#replace-return-value) or [`ReplaceBooleanValue`](#replace-boolean-value) replaces, and its fallback already is what they would put there, as `return n() ?? 0`, `return b() ?? false` or `return b() ?? (unsafe false)`, their mutant would be this one's code, so they leave it to this operator while it is on. `b() ?? false` keeps its `true`. `--mutant` still finds their mutant.

The mutant is placed where the expression starts, so each link of a chain has a place, and a switch, of its own. A comment beside the expression stays where it was, and `return(a) ?? b` becomes `return b`, with a space, though `return(a) ?? .low` becomes `return.low`, which needs none. `x=a ?? -1` becomes `x=(-1)` and `x=a ?? .low` becomes `x=(.low)`, in parentheses, which a report shows too. Its coverage goes by the `??`: the fallback runs only when the left side is nil, and where the tests never make it nil, the mutant still shows whether they notice the value it has. A later link of a chain is in the fallback before it, so it counts as run only when that fallback ran.

A few of these mutants don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild: a fallback that takes its type from where it is, in a place other than those above that gives it none, as `var pending = Array(names ?? [])`, whose `Array([])` is an array of `Any`, as `Array`'s initializer is generic, which the code after it may not take. So does `(angle ?? .pi / 2).rounded()`: operators between implicit members and numbers are replaced as a member's or a subscript's base and as what a closure gives, as some compile there, such as `.pi * 2.0`. A stored property's, a `static`'s or a global's value is switched as an `if` expression, so the build error is blamed on its whole switch, which also leaves out the other operators' mutants of that value.

Some make the compiler warn, which is a build error only [with warnings as errors](getting-started.md#before-a-long-run), as [`ReplaceReturnValue`](#replace-return-value)'s do: a local whose only reader was the left side, as `cached` in `let cached = lookup(); return cached ?? fallback`, which is now never used, as Swift warns of a `let` or `var` that is initialized and never read; a closure whose only use of a captured name, as `self` in `[weak self]`, was the left side; a `try` left over a member or call that doesn't throw, as in `try load() ?? cache.value`, whose `try cache.value` makes the compiler warn that nothing in the `try` throws; and a number fallback compared with a literal or a constant in the condition of an `if`, `guard` or `while`, or a `switch` on such a fallback, as `if (count ?? 0) > 0` becoming `if (0) > 0`, whose other branch the compiler says will never be executed.

### Mutating a nil-coalescing expression
```swift
func displayName(for user: User) -> String {
    return user.nickname ?? user.fullName
}
```

becomes

```swift
func displayName(for user: User) -> String {
    return user.fullName
}
```

## Swap Range Operator
The swap range operator, `SwapRangeOperator`, swaps the two range operators, based on this table:

Original Operator | Changed Operator
------------------|-----------------
`...`|`..<`
`..<`|`...`

The purpose of this operator is to highlight whether your tests check where a range ends. `0...5` includes 5 and `0..<5` doesn't, so the mutant does one step too many or one too few, and survives unless some test notices. It does for ranges what [`RelationalBoundary`](#relational-boundary) does for comparisons. A range with one end, as `2...` or `..<5`, is left alone: `..<5` and `...5` would swap, but Swift has no `5..<`.

The two operators make values of different types, `Range` and `ClosedRange`, and a syntax tree has no types. Much code takes only one of the two, as SwiftUI's `lineLimit(2...4)` does, and a swap there wouldn't compile. So a range is swapped only where Swift takes either:

* **What a `for` loop goes through,** as in `for index in 0..<count`.
* **A subscript's one argument,** as in `items[0..<3]`.
* **A pattern,** as in `case 200..<300:`, `if case .failed(400...499) = reply` and `0...9 ~= digit`.
* **What a member is called on,** as in `(0..<count).map { … }` and `(1...5).contains(level)`.
* **What a few calls are given:** `Array`, `ContiguousArray`, `Set`, `zip`, `append(contentsOf:)`, `replaceSubrange`, `removeSubrange`, `IndexSet(integersIn:)` and `NSRange`.

Anywhere else a range is left alone: one that is stored, returned or compared, a branch of a `?:`, or the argument of any other call. So `let valid = 0..<5` gets no mutant, even if all that reads `valid` would take either. Four kinds of member are left out too:

* **`lowerBound` and `upperBound`,** which give the same value for both ranges, so no test could tell.
* **`clamped(to:)`,** which takes a range of the same type, and **`formatted()`,** which only a range of dates made with `..<` has.
* **`randomElement()`.** What it gives is chance, so the mutant would be killed in one run and survive in the next. `Int.random(in: 0..<5)` is left alone for the same reason.

A few mutants still don't compile, and are [left out as build errors](what-gets-mutated.md#mutants-that-dont-compile), at the cost of a rebuild: one of a range given to a member or subscript that your project adds to only one of the two types, and one of a range whose type shows in what the member gives, where the code around it needs one type: a stored property or a `some` type, as in `let steps = (0..<5).lazy.map { $0 * 2 }`, a branch of a `?:`, what a closure returns, a type written out, as in `return (0..<count).dropFirst()` from a function that returns `Range<Int>`, or an index, as in `return (0..<count).firstIndex(where: isFree)` from one that returns `Int?`.

A swap from `..<` to `...` often reads past the end of an array, as `for index in 0..<items.count { use(items[index]) }` does, and crashes. That kills the mutant, as any test that runs the loop would.

### Mutating a range
```swift
for page in 1...pageCount {
    // something happens here
}
```

becomes

```swift
for page in 1..<pageCount {
    // something happens here
}
```

## Where a changed operator is placed

`ChangeArithmeticOperator`, `SwapRangeOperator`, `ChangeLogicalConnector`, `RelationalBoundary` and `RelationalOperatorReplacement`'s swap each change one operator. The line and column they give it, which reports show and `--mutant` and `triage` take, are the operator's own wherever it follows its left operand on the same line. They differ in two ways:

* **The place of an operator that starts a line,** or that only a comment comes before there. `ChangeArithmeticOperator` and `SwapRangeOperator` place the mutant at the operator. The other three place it at the end of the last line of code above, after any comment on that line.
* **The text of the change, when a comment is beside the operator:** one that follows it on its line, or any between the last line of code above and an operator that starts a line. `ChangeArithmeticOperator` and `SwapRangeOperator` leave the comment out. The other three keep it, with the line break and indentation between it and the operator if it's on a line above.

So for these two statements:

```swift
let both = isOpen // since launch
    && isReady
let either = isOpen || /* or */ isReady
```

`ChangeLogicalConnector` places the first mutant on line 1, after the comment, as `changed && to ||`, and names the second `changed || /* or */ to &&`. With `-` in their place, `ChangeArithmeticOperator` would place the first on line 2, at the `-`, and name both `changed - to +`.

The comment itself stays in the mutated code either way. The three are older than the other two, and keep their places and text so that the results files, baselines and triage entries that name them still match. The [Stryker and SARIF reports](reports.md#the-stryker-and-sarif-reports) give the operator's own place, without the comment, for all five.

The place also decides what a [`muter:disable-next-line`](what-gets-mutated.md#leaving-code-out) leaves out. For `ChangeArithmeticOperator` and `SwapRangeOperator`, that is the operators on the next line. For the other three, an operator that starts the line after that is left out too, as it is reported on the line the comment leaves out.

## What each operator catches and costs

SwiftMutator has no tiers of operators: all twelve run by default, and `--operators`, `--skip-operators` and the `operators` and `skipOperators` keys narrow a run. These numbers, from each run's `results.jsonl`, are why. Killed and survived are shares of the mutants tested, so they leave out build errors.

Operator | SwiftProjectLint: mutants | Killed | Survived | Timed out | Build errors | SwiftCloneDetector: mutants | Killed | Survived | Timed out | Build errors
---------|-----|-----|-----|---|---|-----|-----|-----|---|---
`NegateConditional` | 122 | 89% | 9% | 2 | 0 | 90 | 92% | 8% | 0 | 0
`RelationalOperatorReplacement` | 500 | 58% | 42% | 1 | 0 | 213 | 55% | 45% | 0 | 0
`RelationalOperatorReplacement`, before its sufficient set | 185 | 86% | 13% | 1 | 0 | 115 | 77% | 22% | 1 | 0
`ReplaceBooleanValue` | 1180 | 80% | 19% | 4 | 0 | 54 | 74% | 26% | 0 | 0
`ReplaceReturnValue` | 500 | 87% | 12% | 2 | 0 | 75 | 85% | 15% | 0 | 0
`ReplaceNilCoalescing` | 240 | 60% | 40% | 0 | 2 | 7 | 43% | 57% | 0 | 0
`SwapRangeOperator` | 25 | 80% | 20% | 0 | 0 | 13 | 85% | 15% | 0 | 0
`RemoveSideEffects` | 94 | 81% | 18% | 1 | 0 | 45 | 89% | 11% | 0 | 0
`FlipBooleanLiteral` | 1335 | 79% | 20% | 6 | 0 | 25 | 72% | 28% | 0 | 0
`SwapTernary` | 19 | 79% | 21% | 0 | 0 | 23 | 52% | 48% | 0 | 0
`ChangeArithmeticOperator` | 217 | 61% | 35% | 8 | 1 | 53 | 68% | 30% | 1 | 0
`ChangeLogicalConnector` | 51 | 61% | 39% | 0 | 0 | 27 | 63% | 37% | 0 | 0
`RelationalBoundary` | 29 | 48% | 52% | 0 | 0 | 88 | 35% | 65% | 0 | 0

Measured on 5 November 2026, on SwiftProjectLint `76fcfca9` at 4 workers and SwiftCloneDetector `e03e865` with all eight. On SwiftProjectLint, the two new operators ran in full, and the six older ones as a random sample of 500 of their 5,534 mutants, so their counts there are small. `FlipBooleanLiteral`'s run there came before the last changes to `ChangeArithmeticOperator`, which don't touch its mutants: four plans since find the same ones, but for up to 2 fewer or 1 more as coverage runs reach a little more or less of the project. `ReplaceBooleanValue` ran alone, in full, on 8 November, on the same commits of both projects. So did `ReplaceReturnValue`, later that day: on SwiftProjectLint a random sample of 500 of its 1,267 mutants (seed 124), on SwiftCloneDetector all 75. `ReplaceNilCoalescing` ran alone, in full, on 20 November, on the same commits: on SwiftProjectLint the 240 of its mutants that the tests reach, as 27 more weren't tested, and on SwiftCloneDetector all 7. `SwapRangeOperator` ran alone, in full, on 24 December, on the same commits with 4 workers: all 25 of its mutants on SwiftProjectLint, and on SwiftCloneDetector the 13 of its 14 whose code the tests ran.

`RelationalOperatorReplacement`'s first row is its sufficient set, which gives each comparison two mutants, a swap and a constant or two constants. It ran alone on 8 November, on the same commits: on SwiftProjectLint a random sample of 500 of its 3,694 mutants (seed 124), on SwiftCloneDetector all of them. Its second row was measured on 5 November, when it gave each comparison one mutant, `==` swapped for `!=` and `<` reversed to `>`. `NegateConditional`'s row is from then too, and its counts no longer hold, as it now leaves every comparison to `RelationalOperatorReplacement`, not only `==` and `!=`. `ReplaceBooleanValue`'s row, from a run of it alone, holds the comparisons it now leaves to `RelationalOperatorReplacement` in a run of both.

* **Nearly every mutant builds.** 3 of these 5,325 mutants were build errors, 2 of them `ReplaceNilCoalescing`'s, of kinds its section names. On its own five projects, swift-mutation-testing counts 12.1% of its arithmetic mutants and 11.5% of its boolean-literal ones as unviable, and it keeps both out of its default tier. Its rules and its projects differ, so the figures aren't like for like.
* **Kill rates don't sort the operators into tiers.** `SwapTernary` is 79% on one project and 52% on the other, a wider gap than between most operators. `ChangeLogicalConnector` and `SwapTernary` are in swift-mutation-testing's default tier, yet here they score below `RemoveSideEffects`, which isn't. A low rate can also be an operator doing its job: a `RelationalBoundary` mutant survives unless a test checks the edge value.
* **The sufficient set asks more of the tests.** It gave about 1.8 times as many mutants as the reversal and the swap did, 3,694 on SwiftProjectLint against an estimated 2,050, and 213 on SwiftCloneDetector against 115, and the tests killed far fewer: 58% against 86%, and 55% against 77%. Each of its mutants is wrong on only part of the inputs, as `a != b` for `a < b` is only where `a > b`, so it survives unless a test checks that part, where a reversal was wrong almost everywhere. None failed to build.
* **Survivors can cluster.** 55 of `ChangeArithmeticOperator`'s 76 survivors on SwiftProjectLint track a depth: a recursive call's `depth + 1`, or a counter such as `typeNestingDepth -= 1`.
* **The cost differs more than the catch.** `FlipBooleanLiteral` gave 1,335 mutants on one project and 25 on the other. The two new operators together add 28% to SwiftProjectLint's mutants and 20% to SwiftCloneDetector's. On SwiftProjectLint a mutant took 8.6 s on average under the six older operators, 9.4 s under `FlipBooleanLiteral` and 14.1 s under `ChangeArithmeticOperator`. `ReplaceBooleanValue` gave 1,180 mutants, two for each of 590 values, on SwiftProjectLint, at 7.0 s each, so 46 minutes at 4 workers, and 54 on SwiftCloneDetector. `ReplaceReturnValue` gave 1,267, one for each value, on SwiftProjectLint, about as many as `FlipBooleanLiteral` and `ReplaceBooleanValue`, at 5.4 s each, so about 29 minutes at 4 workers for all of them, and 75 on SwiftCloneDetector. `ReplaceNilCoalescing` gave 240 on SwiftProjectLint, at 12.3 s each, so about 12 minutes at 4 workers, and 7 on SwiftCloneDetector.
* **Most range kills are crashes.** 23 of `SwapRangeOperator`'s 31 kills on the two projects are crashes, as when `0...items.count` reads past the end of an array, so they show only that a test runs the line. 4 of its 7 survivors are loops that run a set number of times, as `for _ in 0..<4`, which no test checks for one more, and 2 change nothing, as one more element in an array that is only read up to its old end.
* **Arithmetic times out most.** On SwiftProjectLint 3.7% of its mutants timed out, against 0.8% for the six older operators and 0.4% for `FlipBooleanLiteral`. All 8 were `+=` or `-=`, as in `index += 1`, and running them again took 14 of that 32-minute run's minutes.

A project that finds an operator too costly can turn it off, as with `skipOperators: [FlipBooleanLiteral]`. Two projects are few, and numbers from more could change this.
