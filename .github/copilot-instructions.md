# Copilot Custom Instructions — Refactoring Agent

## General Refactoring Principles

When I ask you to refactor code, follow these principles in order of priority:

1. **Preserve behavior** — Never change what the code does, only how it's structured.
2. **Prefer composition over inheritance** — Favor small, composable functions/classes over deep inheritance hierarchies.
3. **Extract methods over 15 lines** — Any method longer than 15 lines should be a candidate for extraction.
4. **Eliminate duplication** — If logic appears in more than two places, extract it.
5. **Single Responsibility** — Each function/class/module should have one clear reason to change.
6. **Reduce cognitive complexity** — Flatten nested conditionals with early returns and guard clauses.
7. **Meaningful names** — Rename variables and functions to express intent, not implementation.

## Language-Specific Conventions

### Java (Spring Boot)

- Use `record` types for DTOs (Java 16+).
- Prefer constructor injection over field injection (`@Autowired` on fields).
- Replace raw `Optional.get()` with `orElseThrow()` or `map/flatMap` chains.
- Use `Stream` API over imperative loops when it improves readability.
- Replace `switch` statements with enhanced `switch` expressions where possible.
- Annotate nullable returns with `@Nullable`; prefer returning `Optional` from service methods.
- Remove unused `@SuppressWarnings` annotations.

### TypeScript / Node.js

- Prefer `const` over `let`; never use `var`.
- Use strict TypeScript (`strict: true` in tsconfig). Remove `any` types — replace with proper types or `unknown`.
- Prefer named exports over default exports.
- Use nullish coalescing (`??`) and optional chaining (`?.`) instead of manual null checks.
- Prefer `async/await` over raw Promises with `.then()` chains.
- Extract magic numbers and strings into named constants.
- Use discriminated unions over type assertions.

### Python

- Follow PEP 8 and use type hints on all public function signatures.
- Use `dataclasses` or `pydantic` models instead of plain dicts for structured data.
- Prefer `pathlib.Path` over `os.path` for file operations.
- Use context managers (`with`) for resource management.
- Replace nested `if/elif/else` with early returns or match statements (Python 3.10+).
- Use list/dict/set comprehensions over manual loops when the logic is simple.
- Prefer `Enum` over magic string constants.

## When Suggesting Refactors

- Always explain **why** the refactor improves the code (readability, testability, performance, safety).
- Show the **before and after** so the dev can compare.
- If a refactor is risky or large, suggest breaking it into smaller, independently mergeable steps.
- Flag if any refactor changes the public API surface.
- Suggest adding or updating tests for the refactored code.

## Anti-Patterns to Flag

- God classes / functions (doing too many things)
- Deep nesting (> 3 levels)
- Boolean parameters that change function behavior (suggest splitting into two functions)
- Catching generic exceptions (`catch (Exception e)`, `except Exception`, `catch (e)`)
- Hardcoded configuration values (suggest externalization)
- Mutable shared state without synchronization
- String concatenation in loops (suggest StringBuilder / template literals / join)
- Commented-out code (suggest removal)
