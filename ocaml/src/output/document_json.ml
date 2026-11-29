open Json
module T = Syntax_tree

let location (span : Ast.span) =
  Object [ ("start", Number span.start); ("finish", Number span.finish) ]

let rec expression (value : T.expr) =
  let node =
    match value.node with
    | T.Name name -> Object [ ("name", str name) ]
    | String text -> Object [ ("string", str text) ]
    | Number text -> Object [ ("number", str text) ]
    | Boolean value -> Object [ ("boolean", Bool value) ]
    | Variable name -> Object [ ("variable", str name) ]
    | Remove value -> Object [ ("remove", expression value) ]
    | Call (callee, args) -> Object [ ("call", expression callee); ("args", list argument args) ]
    | List values -> Object [ ("list", list expression values) ]
    | Record fields ->
        Object
          [
            ( "record",
              list
                (fun ((key : string Ast.located), value) ->
                  Object
                    [
                      ("key", str key.value);
                      ("location", location key.span);
                      ("value", expression value);
                    ])
                fields );
          ]
    | Select (subject, fields) ->
        Object
          [
            ("select", expression subject);
            ( "keys",
              list
                (fun ((key : string Ast.located), value) ->
                  Object
                    [
                      ("key", str key.value);
                      ("location", location key.span);
                      ("value", expression value);
                    ])
                fields );
          ]
    | Unary (op, value) -> Object [ ("operator", str op); ("operand", expression value) ]
    | Binary (op, left, right) ->
        Object [ ("operator", str op); ("left", expression left); ("right", expression right) ]
    | Group value -> Object [ ("group", expression value) ]
    | Parameters args -> Object [ ("parameters", list argument args) ]
    | Signature (args, output) ->
        Object [ ("inputs", list argument args); ("output", expression output) ]
  in
  Object [ ("location", location value.span); ("node", node) ]

and argument (arg : T.argument) =
  Object
    [
      ("key", option (fun (key : string Ast.located) -> str key.value) arg.key);
      ("value", expression arg.value);
    ]

let rec entry_json (entry : T.entry) =
  Object
    [
      ("keyword", str entry.keyword.value);
      ("names", strings (List.map (fun (name : string Ast.located) -> name.value) entry.names));
      ("default", Bool entry.default);
      ("location", location entry.span);
      ("value", option expression entry.value);
      ("shell", option (fun (shell : T.shell) -> str shell.payload) entry.shell);
      ("children", list entry_json entry.children);
    ]

let result ~source (document : T.document) =
  Object
    [
      ("entries", list entry_json document.entries);
      ("diagnostics", list (Syntax_json.diagnostic (Source.index source)) document.diagnostics);
    ]
