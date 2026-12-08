# Code-Docs Exception Allows One Doc per Package

The `code-docs` block from `2026-12-08-1100-code-docs-section.md` (#632)
allowed "a doc per module". The owner's personal rule reads "one package or
module doc". The shorter wording was a byte trim that changed the meaning: in
Python, Rust, JS/TS, and Elixir every file is a module, so it licensed a
header docstring in every file. That note described the change as dropping
the "package" alternative, which undersold it.

## Decisions

- **Chose one doc per package over one per module.** The owner asked which
  was more useful, and the agent recommended this. A package is where
  readers look for an overview and where doc tools render one: pkg.go.dev, a
  Rust crate's front page, and Python's `help()` on a package. "How parts
  fit" spans files, so it belongs there.
  Per-file headers mostly restate the filename, go stale without failing
  anything, and cost context on every file an agent opens.
- **Left per-module docs to project conventions.** An ecosystem or linter
  that expects module docs, such as Elixir's `@moduledoc` or pydocstyle's
  D100, is a project convention the block already exempts. A single-module
  project's module is its package.
- **Pointed the external-fact and how-parts-fit destination at the package
  doc or README,** to match the exception.

The managed blocks now total 19,991 of the 20,000-byte budget.

Revisit when a downstream project's agents can't find a home for module-level
facts that tests and types can't carry.
