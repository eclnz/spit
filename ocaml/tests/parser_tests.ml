open Ast
module T = Syntax_tree

let check value message = if not value then failwith message

let valid ?(kind = Schema.Pipeline) source =
  let document = Parser.document ~kind source in
  if document.diagnostics <> [] then
    failwith (Json.to_string (Document_json.result ~source document));
  document

let invalid ?(kind = Schema.Pipeline) source fragment =
  let document = Parser.document ~kind source in
  check (document.diagnostics <> []) ("expected an error: " ^ source);
  check
    (List.exists
       (fun (d : diagnostic) ->
         let message = Diagnostics.render_problem d.problem in
         let n = String.length fragment in
         let rec contains i =
           i + n <= String.length message && (String.sub message i n = fragment || contains (i + 1))
         in
         contains 0)
       document.diagnostics)
    ("missing diagnostic fragment: " ^ fragment ^ " in " ^ source ^ " -> "
    ^ Json.to_string (Document_json.result ~source document));
  document

let source = "source reading: FILE(Readings, ext: \".csv\", dims: [site, day])\n"

let operation =
  "operation clean: (days: MANY(FILE(Readings, ext: \".csv\"), min: 2), offset: FILE(Offset, ext: \
   \".txt\")) -> FILE(Readings, ext: \".csv\")\n\
  \    command: clean {days} {offset} {output}\n"

let test_values () =
  ignore
    (valid (source ^ operation ^ "product cleaned: clean(reading[vary: [day]], calibration)\n"));
  ignore
    (valid "type: Pair($Left, $Right)\nsource x: FILE(Pair(Mean, Box(Mean)), ext: \".nii.gz\")\n");
  ignore
    (valid
       "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", labels: {site: \
        \"place\"})\n\
        default path: \"[{STAGE()}/]{PRODUCT()}[/{ENTITIES()}]\"\n\
        default check: [stats.nonempty, rows(5)]\n\
        default uses: [awk, !python]\n");
  List.iter
    (fun value -> ignore (invalid ("source x: " ^ value) ""))
    [
      "Readings"; "FILE(Readings)"; "FILE(Readings, '.csv')"; "MANY(FILE(Readings, ext: \".csv\"))";
    ];
  ignore (invalid "source x: FILE(Readings, ext: \".csv\", ext: \".tsv\")" "supplied twice");
  ignore (invalid "source x: FILE(ext: \".csv\", Readings)" "positional arguments");
  ignore (invalid "source x: FILE(Readings, ext: \".csv\", colour: \"blue\")" "unknown argument");
  ignore (invalid "source x: FILE(Readings, ext: \".csv\", check: okay)" "expected a list");
  ignore
    (invalid
       "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", labels: {site: place})"
       "quoted text");
  ignore (invalid "product x: f(reading[where: {site: dune}])" "quoted text");
  ignore (valid "product x: f(reading[where: {site: \"dune\", run: 2}])");
  ignore (valid "product x: f(reading[where: {run: \"01\"}])");
  ignore (invalid "product x: f(reading[where: {run: 01}])" "leading zeros");
  ignore (invalid "product x: f(reading[where: {site: \"a\", site: \"b\"}])" "supplied twice");
  ignore
    (invalid "source x: FILE(T, ext: \".csv\", check: [okay])\n    check: [other]" "unknown child");
  ignore (invalid "source x: FILE(Readings, \".csv\")" "one positional subject");
  ignore
    (valid
       "operation f: (x: FILE(T, ext: [\".txt\", \".csv\"])) -> FILE(T)\n\
       \    command: cp {x} {output}");
  ignore (invalid "source x: FILE(T, ext: [\".txt\", \".csv\"])" "quoted text");
  ignore
    (invalid "operation f: (x: FILE(T, ext: [])) -> FILE(T)\n    command: cp {x} {output}"
       "at least one");
  ignore (invalid "stage s:\n    source x: FILE(T, ext: \".csv\")" "file level");
  ignore
    (invalid
       "operation f: (x: FILE(T, ext: \".txt\")) -> FILE(T)\n\
       \    command: cp {x} {output}\n\
       \    resources: {cores: 2}"
       "unknown child");
  ignore
    (valid
       "operation f: (x: FILE(T, ext: \".txt\")) -> FILE(T)\n\
       \    command: cp {x} {output}\n\
       \    cores: 2\n\
       \    memory: \"1G\"");
  ignore (valid "default cores: 2\ndefault memory: \"1G\"");
  ignore (invalid "default path: PRODUCT()" "quoted template")

let test_layout () =
  ignore
    (valid
       "operation clean: (\n\
       \    day: FILE(\n\
       \        Readings,\n\
       \        ext: \".csv\",\n\
       \    ),\n\
        ) -> FILE(Readings, ext: \".csv\")\n\
       \    command: cp {day} {output}\n");
  ignore
    (valid
       "source:\n\
       \    reading: FILE(Readings, ext: \".csv\")\n\
       \        path: \"{site}/{day}\"\n\
        product:\n\
       \    mean: average(reading[vary: [day]])\n");
  ignore (valid "default:\n    ext: \".txt\"\n    check: [okay]\n");
  ignore
    (valid
       "operation:\n\
       \    copy: (x: FILE(Text, ext: \".txt\")) -> FILE(Text)\n\
       \        command: cp {x} {output}\n");
  ignore (invalid "source a: FILE(T, ext: \".csv\")\n\tpath: \"x\"" "tabs");
  ignore (invalid "root: \"a\"\nroot: \"b\"" "supplied twice");
  ignore
    (invalid "source a: FILE(T, ext: \".csv\")\n    path: \"a\"\n    path: \"b\"" "supplied twice");
  ignore (valid "source x: FILE(T, ext: \".csv\") # trailing comment\n# full-line comment\n");
  ignore (valid "source x: FILE(T, # argument comment\n    ext: \".csv\",\n)\n")

let test_expressions () =
  let document =
    valid
      "operation calc: (a: FILE(Mean, ext: \".txt\"), b: FILE(Mean, ext: \".txt\")) -> FILE(Mean)\n\
      \    calculate: ROUND(a + b * 2, digits: 2)\n"
  in
  let child = List.hd (List.hd document.entries).children in
  (match (Schema.entry_value child).node with
  | T.Call (_, [ { value = { node = Binary ("+", _, { node = Binary ("*", _, _); _ }); _ }; _ }; _ ])
    ->
      ()
  | _ -> failwith "arithmetic precedence");
  ignore
    (valid ~kind:Schema.Recipe
       "pipeline: \"p.spit\"\nrequire: GROUPS([site], when: COUNT(reading) >= 2)\n");
  ignore
    (invalid ~kind:Schema.Recipe "require: GROUPS([site], when: 1 < 2 < 3)" "cannot be chained");
  ignore
    (invalid "operation f: (x: FILE(T, ext: \".txt\")) -> FILE(T)\n    calculate: \"a\"" "numeric");
  ignore
    (invalid
       "operation f: (x: FILE(T, ext: \".txt\")) -> FILE(T)\n    command: echo x\n    calculate: 1"
       "exactly one");
  ignore
    (invalid "operation f: (x: FILE(T)) -> FILE(T)\n    command: cp {x} {output}"
       "extension explicitly")

let test_selectors_and_steps () =
  List.iter
    (fun selection -> ignore (valid ("product x: f(" ^ selection ^ ")")))
    [
      "reading[where: {day: \"2025-01-05\"}, vary: [day]]";
      "reading[vary: [day], where: {day: \"2025-01-05\"}]";
      "model[each: [scenario]]";
      "calibration[same: [site]]";
      "reading[first: day]";
    ];
  ignore (invalid "product x: clean(thin(reading), calibration)" "cannot nest");
  ignore (invalid "product x: f(reading[vary: [day], vary: [site]])" "supplied twice");
  ignore (invalid "product x: f(reading[same: [site], first: day])" "conflicting");
  ignore
    (valid
       "operation composite: (x: FILE(T, ext: \".txt\")) -> (result: FILE(T))\n\
       \    steps:\n\
       \        product mid: f(x)\n\
       \        product result: g(mid)\n");
  ignore (invalid "product x: f(reading[sort: [day]])" "unknown selection key");
  ignore (invalid "product x: f(clean(y)[vary: [day]])" "expected");
  ignore (valid "product a, b: split(x)\n    outputs:\n        b:\n            path: \"extra\"\n");
  ignore
    (invalid "product a, b: split(x)\n    outputs:\n        absent:\n            path: \"extra\""
       "unknown bound output")

let test_strings () =
  let value raw =
    let document = valid ("root: " ^ raw) in
    Schema.text_value (Schema.entry_value (List.hd document.entries))
  in
  check (value {|"a\n\t\"\\\/"|} = "a\n\t\"\\/") "JSON escapes";
  check (value {|"\u0061\uD83D\uDE00"|} = "a\240\159\152\128") "Unicode surrogate pair";
  List.iter
    (fun raw -> ignore (invalid ("root: " ^ raw) ""))
    [ {|"\x20"|}; {|"\uDE00"|}; {|"\uD83Dx"|}; {|"unclosed|}; "\"line\nbreak\"" ];
  ignore (valid "root: \"a#b\" # comment")

let test_shell () =
  let text =
    "operation copy: (x: FILE(Text, ext: \".txt\")) -> FILE(Text)\n\
    \    command:\n\
    \        # shell comment\n\
    \        cat <<EOF\n\
    \          indented text [ { \"\n\
    \        EOF\n\n\
    \        echo done  \n\
     product copied: copy(raw)\n"
  in
  let document = valid text in
  let shell = Option.get (List.hd (List.hd document.entries).children).shell in
  check
    (shell.payload = "# shell comment\ncat <<EOF\n  indented text [ { \"\nEOF\n\necho done  \n")
    "opaque shell and indentation";
  check (List.length document.entries = 2) "shell block ends at declaration";
  let inline = valid "operation x: () -> FILE(Text)\n    command: echo # shell comment [ {\n" in
  let shell = Option.get (List.hd (List.hd inline.entries).children).shell in
  check (shell.payload = "echo # shell comment [ {") "inline shell is opaque";
  ignore
    (valid "operation x: () -> FILE(Text)\n    verify: test -s input\n    command: echo okay\n")

let test_locations_and_recovery () =
  let text = "source broken: FILE(T, ext: \".csv\"]\nsource kept: FILE(T, ext: \".txt\")\n" in
  let document = invalid text "mismatched" in
  check (List.length document.entries = 1) "recover after a broken header";
  check
    ((List.hd document.entries).names |> List.hd |> fun n -> n.value = "kept")
    "kept declaration";
  let d = List.hd document.diagnostics in
  check (d.span.source == text && Span.text d.span = "]") "original diagnostic span";
  check (Source.position (Source.index text) d.span.start = (1, 35)) "diagnostic line and column";
  let text = "source bad: FILE(\n    T,\nsource kept: FILE(T, ext: \".csv\")\n" in
  let document = invalid text "unclosed" in
  check (List.length document.entries = 1) "recover after an unclosed value";
  ignore (invalid "product x = f(raw)" "expected");
  ignore (invalid "operation f(x: Mean) -> Mean" "expected");
  ignore (invalid "root data" "expected")

let test_file_kinds () =
  ignore
    (valid ~kind:Schema.Recipe
       "pipeline: \"p.spit\"\n\
        inputs:\n\
       \    reading: \"{site}/*\"\n\
        exclude: reading[where: {site: \"dune\"}]\n\
       \    reason: \"sensor # failure\"\n\
        require: GROUPS([site], when: COUNT(reading[where: {day: \"2025-01-05\"}]) > 0)\n\
        prefer: \"*/calibration.txt\"\n\
        review looked_at: \"reviews.csv\"\n");
  ignore
    (valid ~kind:Schema.Environment
       "tools:\n\
       \    awk: IDENTITY(\"system-awk\")\n\
       \    python: PROBE([\"python3\", \"--version\"])\n");
  ignore (invalid ~kind:Schema.Environment "tools:\n    python: PROBE([])" "program");
  ignore (invalid ~kind:Schema.Environment "tools:\n    python: PROBE([python3])" "quoted text");
  ignore
    (invalid ~kind:Schema.Environment "tools:\n    awk: IDENTITY(\"a\")\n    awk: IDENTITY(\"b\")"
       "supplied twice")

let test_scale () =
  let source =
    String.concat "\n" (List.init 100000 (fun i -> "product p" ^ string_of_int i ^ ": f(raw)"))
  in
  check (List.length (valid source).entries = 100000) "100,000 flat declarations";
  let nested = String.concat "" (List.init 150 (fun _ -> "Box(")) ^ "Mean" ^ String.make 150 ')' in
  ignore (invalid ("source x: FILE(" ^ nested ^ ", ext: \".txt\")") "128");
  let stages =
    String.concat "\n"
      (List.init 140 (fun i -> String.make (i * 4) ' ' ^ "stage s" ^ string_of_int i ^ ":"))
  in
  ignore (invalid stages "128");
  let expression = String.concat "+" (List.init 10000 (fun _ -> "1")) in
  ignore (invalid ("operation x: () -> FILE(T)\n    calculate: " ^ expression) "128")

let read_file path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in channel)
    (fun () -> really_input_string channel (in_channel_length channel))

let () =
  List.iter
    (fun test -> test ())
    [
      test_values;
      test_layout;
      test_expressions;
      test_selectors_and_steps;
      test_strings;
      test_shell;
      test_locations_and_recovery;
      test_file_kinds;
      test_scale;
    ];
  let weather = Sys.argv.(1) in
  Array.iter
    (fun folder ->
      let folder = Filename.concat weather folder in
      if Sys.is_directory folder then
        Array.iter
          (fun name ->
            let kind =
              match Filename.extension name with
              | ".spitin" -> Some Schema.Recipe
              | ".spitenv" -> Some Environment
              | ".spit" -> Some Pipeline
              | _ -> None
            in
            Option.iter
              (fun kind -> ignore (valid ~kind (read_file (Filename.concat folder name))))
              kind)
          (Sys.readdir folder))
    (Sys.readdir weather);
  print_endline
    "Parser checks passed: grammar, schemas, locations, recovery, shell payloads, weather examples \
     and scale."
