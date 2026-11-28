# Prototype language parser plan

Implement the agreed language in `ocaml/language-spec.md`. The Rust compiler is unchanged.

- [ ] Define declarations, expression grammar, argument schemas, shell boundaries and validation phases in the specification.
- [ ] Implement a source-located expression reader and indentation reader shared across file kinds.
- [ ] Validate declaration and built-in schemas separately from syntax parsing; lower pipelines for the compiler.
- [ ] Replace the prototype examples and parser tests with the specified syntax, including recipes and tool environments.
- [ ] Run parser and compiler checks, review diagnostics, and record any compiler capabilities outside the parser contract.

No implementation commits have been made in this work.
