open Plan_support

let library =
  {|operation copy: (x: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {x} {output}
operation inner: (x: FILE(Text, ext: ".txt")) -> (result: FILE(Text, ext: ".txt"))
    steps:
        product result: copy(x)
operation outer: (x: FILE(Text, ext: ".txt")) -> (result: FILE(Text, ext: ".txt"))
    steps:
        product first: inner(x)
        product result: inner(first)
|}

let tests =
  [
    test "nested_repeated_calls_keep_source_order_and_parent_origins" ~files:[ "input/a.txt" ]
      ~texts:[ ("lib.spit", library) ]
      {|use lib: "lib.spit"
source raw: FILE(Text, ext: ".txt", dims: [id])
    path: "input/{id}"
default path: "out/{PRODUCT()}/{id}"
stage early:
    product early: lib.outer(raw)
product later: lib.outer(raw)
|}
      [
        plan
          [
            jobs 4;
            at "calls.*.operation"
              {|["lib.outer","lib.inner","lib.inner","lib.outer","lib.inner","lib.inner"]|};
            at "calls.*.instance"
              {|["early","early::first","early","later","later::first","later"]|};
            at "calls.*.parent" {|[null,0,0,null,3,3]|};
            at "calls.*.file" {|[1,1,1,1,1,1]|};
            at "calls.*.at.file" {|[0,1,1,0,1,1]|};
            at "calls.*.at.line" {|[6,8,9,7,8,9]|};
            at "jobs.*.origin.file" {|[1,1,1,1]|};
            at "jobs.*.origin.line" {|[5,5,5,5]|};
            at "jobs.*.origin.call" {|[4,1,5,2]|};
          ];
      ];
    test "identical_library_text_keeps_distinct_file_identities" ~files:[ "input/a.txt" ]
      ~texts:[ ("a.spit", library); ("b.spit", library) ]
      {|use a: "a.spit"
use b: "b.spit"
source raw: FILE(Text, ext: ".txt", dims: [id])
    path: "input/{id}"
default path: "out/{PRODUCT()}/{id}"
product first: a.inner(raw)
product second: b.inner(first)
|}
      [
        plan
          [
            jobs 2;
            at "pipeline_files.*.path" {|["pipeline.spit","a.spit","b.spit"]|};
            at "calls.*.file" {|[1,2]|};
            at "calls.*.at.line" {|[6,7]|};
            at "jobs.*.origin.file" {|[1,2]|};
          ];
      ];
    test "a_primitive_step_keeps_its_written_location" ~files:[ "input/a.txt" ]
      {|source raw: FILE(Text, ext: ".txt", dims: [id])
    path: "input/{id}"
operation copy: (x: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {x} {output}
product made: copy(raw)
    path: "out/{id}"
|}
      [ plan [ jobs 1; at "calls" "[]"; at "jobs.0.origin" {|{"call":null,"file":0,"line":5}|} ] ];
  ]
