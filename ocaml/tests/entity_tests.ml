open Plan_support

let tests =
  [
    test
      ~sources:[ source "raw" ~typ:"" ~path:"" [ "sub"; "ses"; "run" ] ]
      ~datasets:[]
      ~files:[ "raw/subject_A_B-ses_01-run_2.txt" ]
      ~texts:[] "one_format_covers_each_shape_without_changing_identity"
      "operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation merge: (x: MANY(FILE(ext: \".txt\"))) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cat {x} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"_\", separator: \"-\", labels: {sub: \
       \"subject\"})\n\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       source raw: FILE(ext: \".txt\", dims: [sub, ses, run])\n\
       product copied: copy(raw)\n\
       product session: merge(copied[vary: [run]])\n\
       product subject: merge(session[vary: [ses]])\n\
       product all: merge(subject[vary: [sub]])\n"
      [
        ( Plan "data",
          [
            at "external_inputs.0.entities" "{\"sub\":\"A_B\",\"ses\":\"01\",\"run\":\"2\"}";
            at "jobs.*.outputs.output.path"
              "[\"copied/subject_A_B-ses_01-run_2.txt\",\"session/subject_A_B-ses_01.txt\",\"subject/subject_A_B.txt\",\"all.txt\"]";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"raw/{ENTITIES()}.txt" [ "sub"; "ses"; "run" ] ]
      ~datasets:[] ~files:[ "raw/sub_1-ses_2-run_3.txt" ] ~texts:[]
      "a_dimensionless_product_drops_an_optional_group"
      "operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation merge: (x: MANY(FILE(ext: \".txt\"))) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cat {x} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"_\", separator: \"-\")\n\
       default path: \"out/[{ENTITIES()}_]{PRODUCT()}\"\n\
       source raw: FILE(ext: \".txt\", dims: [sub, ses, run])\n\
      \    path: \"raw/{ENTITIES()}\"\n\
       product copied: copy(raw)\n\
       product session: merge(copied[vary: [run]])\n\
       product subject: merge(session[vary: [ses]])\n\
       product all: merge(subject[vary: [sub]])\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.path"
              "[\"out/sub_1-ses_2-run_3_copied.txt\",\"out/sub_1-ses_2_session.txt\",\"out/sub_1_subject.txt\",\"out/all.txt\"]";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"raw/{sub}/{ses}/{run}.txt" [ "sub"; "ses"; "run" ] ]
      ~datasets:[] ~files:[ "raw/1/2/3.txt" ] ~texts:[] "an_output_rule_uses_the_format"
      "operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \"\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation merge: (x: MANY(FILE(ext: \"\"))) -> FILE(ext: \"\")\n\
      \    command:\n\
      \        cat {x} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"_\", separator: \"-\", labels: {sub: \
       \"subject\"})\n\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source raw: FILE(ext: \".txt\", dims: [sub, ses, run])\n\
      \    path: \"raw/{sub}/{ses}/{run}\"\n\
       product copied: copy(raw)\n\
       product session: merge(copied[vary: [run]])\n\
       product subject: merge(session[vary: [ses]])\n\
       product all: merge(subject[vary: [sub]])\n"
      [ (Plan "data", [ at "jobs.2.outputs.output.path" "\"out/subject/subject_1\"" ]) ];
    test
      ~sources:[ source "config" ~typ:"" ~path:"in/{ENTITIES()}.txt" [] ]
      ~datasets:[] ~files:[] ~texts:[] "a_dimensionless_source_cannot_use_entities_outside_a_group"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source config: FILE(ext: \".txt\")\n\
      \    path: \"in/{ENTITIES()}\"\n"
      [ (Check, [ problems [ Problem.Entities_without_dimensions "config" ] ]) ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"raw/{ENTITIES()}.txt" [ "sub"; "ses" ] ]
      ~datasets:[]
      ~files:[ "raw/subject_id:A_b-ses:01.txt" ]
      ~texts:[] "entity_values_and_labels_are_written_without_escaping"
      "default entities: ENTITY_FORMAT(assignment: \":\", separator: \"-\", labels: {sub: \
       \"subject_id\"})\n\
       source raw: FILE(ext: \".txt\", dims: [sub, ses])\n\
      \    path: \"raw/{ENTITIES()}\"\n\
       operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \"\")\n\
      \    command: cp {x} {output}\n\
       product copied: copy(raw)\n\
      \    path: \"out/{PRODUCT()}/{ENTITIES()}\"\n"
      [
        ( Plan "data",
          [
            at "external_inputs.0.entities" "{\"sub\":\"A_b\",\"ses\":\"01\"}";
            at "jobs.0.outputs.output.path" "\"out/copied/subject_id:A_b-ses:01\"";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"in/{ENTITIES()}.txt" [ "sub"; "ses" ] ]
      ~datasets:[] ~files:[ "in/sub_1-ses_2.txt" ] ~texts:[]
      "a_stage_spelling_covers_its_products_and_the_stages_nested_in_it"
      "operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"_\", separator: \"-\")\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       source raw: FILE(ext: \".txt\", dims: [sub, ses])\n\
      \    path: \"in/{ENTITIES()}\"\n\
       product first: copy(raw)\n\
       stage post:\n\
      \    default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\", labels: {sub: \
       \"subject\"})\n\n\
      \    product second: copy(first)\n\
      \    stage inner:\n\
      \        product third: copy(second)\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.path"
              "[\"out/first/sub_1-ses_2.txt\",\"out/second/subject=1__ses=2.txt\",\"out/third/subject=1__ses=2.txt\"]";
          ] );
      ];
    test "a_recipe_uses_the_pipeline_entity_format_for_source_and_output_paths"
      ~files:[ "rec/sub_1-ses_2.txt" ]
      {|operation copy: (x: FILE(ext: ".txt")) -> FILE(ext: ".txt")
    command: cp {x} {output}
default entities: ENTITY_FORMAT(assignment: "_", separator: "-")
default path: "out/{PRODUCT()}/{ENTITIES()}"
source raw: FILE(ext: ".txt", dims: [sub, ses])
product first: copy(raw)
|}
      [
        recipe
          {|pipeline: "pipeline.spit"
root: "data"
inputs:
    raw: "rec/{ENTITIES()}"
|}
          [
            at "external_inputs.0.path" {json|"rec/sub_1-ses_2.txt"|json};
            at "external_inputs.0.entities" {|{"sub":"1","ses":"2"}|};
            at "jobs.*.outputs.output.path" {|["out/first/sub_1-ses_2.txt"]|};
          ];
      ];
    test "a_recipe_cannot_override_the_pipeline_entity_format" ""
      [
        recipe
          {|pipeline: "pipeline.spit"
root: "data"
default entities: ENTITY_FORMAT(assignment: "-", separator: "_")
|}
          [ parses [ Ast.Syntax_error "unknown recipe entry `entities`" ] ];
      ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"" [ "sub" ]; source "config" ~typ:"" ~path:"" [] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_default_that_needs_entities_leaves_a_dimensionless_source_to_its_own_rule"
      "default entities: ENTITY_FORMAT(assignment: \"_\", separator: \"-\")\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       source raw: FILE(ext: \".txt\", dims: [sub])\n\
       source config: FILE(ext: \".txt\")\n"
      [ (Check, []) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "labels_are_children_of_entity_format"
      "default entities: ENTITY_FORMAT(labels: {sub: \"subject\"})\n"
      [ (Check, [ parses [ Ast.Syntax_error "missing required argument `assignment`" ] ]) ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"in/{sub}/{ses}" [ "sub"; "ses" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_product_can_share_a_setting_keyword"
      "source raw: FILE(ext: \".txt\")\n\
      \    path: \"input\"\n\
       operation f: (x: FILE(ext: \".txt\")) -> FILE()\n\
      \    command: cp {x} {output}\n\
       product entities: f(raw)\n\
      \    path: \"entities\"\n"
      [ (Check, []) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_format_requires_assignment"
      "default entities: ENTITY_FORMAT(separator: \"_\")\n"
      [ (Check, [ parses [ Ast.Syntax_error "missing required argument `assignment`" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_format_requires_separator"
      "default entities: ENTITY_FORMAT(assignment: \"=\")\n"
      [ (Check, [ parses [ Ast.Syntax_error "missing required argument `separator`" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_format_rejects_unknown_arguments"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", prefix: \"x\")\n"
      [ (Check, [ parses [ Ast.Syntax_error "unknown argument `prefix`" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_assignment_is_quoted"
      "default entities: ENTITY_FORMAT(assignment: equal, separator: \"_\")\n"
      [ (Check, [ parses [ Ast.Syntax_error "expected quoted text" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_separator_is_quoted"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: underscore)\n"
      [ (Check, [ parses [ Ast.Syntax_error "expected quoted text" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_labels_are_a_record"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", labels: [])\n"
      [ (Check, [ parses [ Ast.Syntax_error "expected a record" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_label_values_are_quoted"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", labels: {site: place})\n"
      [ (Check, [ parses [ Ast.Syntax_error "expected quoted text" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_separator_stays_in_a_component"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"/\")\n"
      [
        ( Check,
          [
            parses
              [
                Ast.Syntax_error "entity separators must be nonempty text within one path component";
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_assignment_stays_in_a_component"
      "default entities: ENTITY_FORMAT(assignment: \"/\", separator: \"_\")\n"
      [
        ( Check,
          [
            parses
              [
                Ast.Syntax_error "entity separators must be nonempty text within one path component";
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_assignment_is_not_empty"
      "default entities: ENTITY_FORMAT(assignment: \"\", separator: \"_\")\n"
      [
        ( Check,
          [
            parses
              [
                Ast.Syntax_error "entity separators must be nonempty text within one path component";
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_format_rejects_duplicate_labels"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", labels: {a: \"same\", \
       b: \"same\"})\n"
      [
        ( Check,
          [
            parses [ Ast.Syntax_error "`same` supplied twice; first supplied at line 1, column 75" ];
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"in/{sub}/{ses}" [ "sub"; "ses" ] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_bad_entities_declaration_default entities: {key}_{value} separated \"-\"\n\
       entities other: subject"
      "default entities: ENTITY_FORMAT(assignment: \"_\", separator: \"-\", labels: {other: \
       \"subject\"})\n\n\
       source raw: FILE(ext: \"\", dims: [sub, ses])\n\
      \    path: \"in/{sub}/{ses}\"\n"
      [ (Check, [ problems [ Problem.Label_unknown "other" ] ]) ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"in/{sub}/{ses}" [ "sub"; "ses" ] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_bad_entities_declaration_default entities: {key}_{value} separated \"-\"\n\
       entities sub: ses"
      "default entities: ENTITY_FORMAT(assignment: \"_\", separator: \"-\", labels: {sub: \
       \"ses\"})\n\n\
       source raw: FILE(ext: \"\", dims: [sub, ses])\n\
      \    path: \"in/{sub}/{ses}\"\n"
      [ (Check, [ problems [ Problem.Label_is_dimension { dim = "sub"; label = "ses" } ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_entity_label_is_supplied_once"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", labels: {sub: \
       \"subject\", sub: \"participant\"})\n"
      [
        ( Check,
          [
            parses [ Ast.Syntax_error "`sub` supplied twice; first supplied at line 1, column 75" ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "entity_format_rejects_duplicate_keys"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\", labels: {site: \"a\", \
       site: \"b\"})\n"
      [
        ( Check,
          [
            parses [ Ast.Syntax_error "`site` supplied twice; first supplied at line 1, column 75" ];
          ] );
      ];
  ]
