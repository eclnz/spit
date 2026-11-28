# Prototype language parser plan

Implement the agreed language in `ocaml/language-spec.md`. The Rust compiler is unchanged.

- [x] Define declarations, expression grammar, argument schemas, shell boundaries and validation phases in the specification.
- [x] Implement a source-located expression reader and indentation reader shared across file kinds.
- [x] Validate declaration and built-in schemas separately from syntax parsing; lower pipelines for the compiler.
- [x] Replace the prototype examples and parser tests with the specified syntax, including recipes and tool environments.
- [ ] Run parser and compiler checks, review diagnostics, and record any compiler capabilities outside the parser contract.

Still to do: `{SET(dim, "v")}` in discovery; `examples/runnable` and the runner's test pipelines in the new syntax.
