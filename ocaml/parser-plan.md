# Prototype language parser plan

Implement the agreed language in `ocaml/language-spec.md`.

- [x] Define declarations, expression grammar, argument schemas, shell boundaries and validation phases in the specification.
- [x] Implement a source-located expression reader and indentation reader shared across file kinds (`5dcb2631`).
- [x] Validate declaration and built-in schemas separately from syntax parsing; lower pipelines for the compiler (`5dcb2631`).
- [x] Replace the prototype examples and parser tests with the specified syntax, including recipes and tool environments (`5dcb2631`); convert the runnable examples and runner integration pipelines (`fa943195`).
- [x] Run parser and compiler checks, review diagnostics, and record any compiler capabilities outside the parser contract (`fa943195`, verified by the continuation's native parser, plan, compiler and CLI suites).

Still to do under [#422](https://github.com/eclnz/spit/issues/422): `{SET(dim, "v")}` in discovery. The parser rejects it explicitly in `ocaml/src/syntax/pattern.ml`.
