open Plan_support

let tests =
  [
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ] ~texts:[]
      "an_operation_completes_the_default_path_with_its_outputs_extensions"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \"\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       operation align: (input: FILE(Image, ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
      \    command:\n\
      \        align {input} {output}\n\
       operation fit: (input: FILE(Image, ext: \".raw\")) -> (weights: FILE(Weights, ext: \
       \".npz\"), quality: FILE(Metrics, ext: \".tar.gz\"))\n\
      \    command:\n\
      \        fit {input} {weights} {quality}\n\
       operation untyped: (input: FILE(ext: \".raw\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        untyped {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product copied: copy(raw)\n\
       product matrix: align(raw)\n\
       product weights, quality: fit(raw)\n\
       product note: untyped(raw)\n"
      [
        ( Plan "data",
          [
            at "jobs.0.outputs.output.path" "\"out/copied/id=a\"";
            at "jobs.1.outputs.output.path" "\"out/matrix/id=a.mat\"";
            at "jobs.2.outputs.weights.path" "\"out/weights/id=a.npz\"";
            at "jobs.2.outputs.quality.path" "\"out/quality/id=a.tar.gz\"";
            at "jobs.3.outputs.output.path" "\"out/note/id=a.txt\"";
            at "external_inputs.0.path" "\"in/a.raw\"";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ] ~texts:[]
      "default_ext_completes_the_default_for_operations_that_declare_none"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \".img\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       operation align: (input: FILE(Image, ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
      \    command:\n\
      \        align {input} {output}\n\
       operation fit: (input: FILE(Image, ext: \".raw\")) -> (weights: FILE(Weights, ext: \
       \".npz\"), quality: FILE(Metrics, ext: \".tar.gz\"))\n\
      \    command:\n\
      \        fit {input} {weights} {quality}\n\
       operation untyped: (input: FILE(ext: \".raw\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        untyped {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       default ext: \".img\"\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product copied: copy(raw)\n\
       product matrix: align(raw)\n\
       product weights, quality: fit(raw)\n\
       product note: untyped(raw)\n"
      [
        ( Plan "data",
          [
            at "jobs.0.outputs.output.path" "\"out/copied/id=a.img\"";
            at "jobs.1.outputs.output.path" "\"out/matrix/id=a.mat\"";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ] ~texts:[]
      "a_stage_ext_applies_to_its_steps_and_nested_stages"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image)\n\
      \    command:\n\
      \        copy {input} {output}\n\
       operation align: (input: FILE(Image, ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
      \    command:\n\
      \        align {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       default ext: \".mif\"\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product outside: copy(raw)\n\
       stage anatomy:\n\
      \    default ext: \".nii.gz\"\n\
      \    product inside: copy(raw)\n\
      \    stage deeper:\n\
      \        product nested: copy(raw)\n\
      \        product matrix: align(raw)\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.path"
              "[\"out/outside/id=a.mif\",\"out/inside/id=a.nii.gz\",\"out/nested/id=a.nii.gz\",\"out/matrix/id=a.mat\"]";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ] ~texts:[] "a_product_path_inherits_the_default_extension"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \".img\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       operation align: (input: FILE(Image, ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
      \    command:\n\
      \        align {input} {output}\n\
       operation fit: (input: FILE(Image, ext: \".raw\")) -> (weights: FILE(Weights, ext: \
       \".npz\"), quality: FILE(Metrics, ext: \".tar.gz\"))\n\
      \    command:\n\
      \        fit {input} {weights} {quality}\n\
       operation untyped: (input: FILE(ext: \".raw\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        untyped {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       default ext: \".img\"\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product copied: copy(raw)\n\
      \    path: \"copies/{id}\"\n\
       product matrix: align(raw)\n\
      \    path: \"transforms/{id}\"\n\
       product weights, quality: fit(raw)\n\
      \    outputs:\n\
      \        weights:\n\
      \            path: \"fits/{id}\"\n\
       product note: untyped(raw)\n"
      [
        ( Plan "data",
          [
            at "jobs.0.outputs.output.path" "\"copies/a.img\"";
            at "jobs.1.outputs.output.path" "\"transforms/a.mat\"";
            at "jobs.2.outputs.weights.path" "\"fits/a.npz\"";
          ] );
      ];
    test
      ~sources:[ source "table" ~typ:"" ~path:"" [ "id" ] ]
      ~datasets:[] ~files:[ "data/table/id=a.csv" ] ~texts:[]
      "a_source_on_the_default_rule_takes_default_ext"
      "operation read_table: (x: FILE(ext: \".csv\")) -> FILE(ext: \".csv\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default path: \"data/{PRODUCT()}/{ENTITIES()}\"\n\
       default ext: \".csv\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source table: FILE(ext: \".csv\", dims: [id])\n\
       product read_table: read_table(table)\n"
      [ (Plan "data", [ at "external_inputs.0.path" "\"data/table/id=a.csv\"" ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "data/image/id=a.nii.gz"; "logs/a.tsv"; "data/table/id=a.csv" ]
      ~texts:[] "a_source_declares_its_extension_as_an_output_does"
      "operation read_image: (x: FILE(ext: \".nii.gz\")) -> FILE(ext: \".csv\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation read_events: (x: FILE(ext: \".tsv\")) -> FILE(ext: \".csv\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation read_table: (x: FILE(ext: \".csv\")) -> FILE(ext: \".csv\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default path: \"data/{PRODUCT()}/{ENTITIES()}\"\n\
       default ext: \".csv\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source image: FILE(Image, ext: \".nii.gz\", dims: [id])\n\
       source events: FILE(ext: \".tsv\", dims: [id])\n\
      \    path: \"logs/{id}\"\n\
       source table: FILE(ext: \".csv\", dims: [id])\n\
       product read_image: read_image(image)\n\
       product read_events: read_events(events)\n\
       product read_table: read_table(table)\n"
      [
        ( Plan "data",
          [
            at "external_inputs.*.path"
              "[\"data/image/id=a.nii.gz\",\"data/table/id=a.csv\",\"logs/a.tsv\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[]
      "a_sources_rule_ending_in_another_extension_is_literal_text"
      "operation read_events: (x: FILE(ext: \".tsv\")) -> FILE(ext: \"\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source events: FILE(ext: \".tsv\", dims: [id])\n\
      \    path: \"logs/{id}\"\n\
       product read_events: read_events(events)\n"
      [ (Check, []) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[]
      "a_default_path_ending_in_another_extension_than_a_sources_is_literal_text"
      "operation read_events: (x: FILE(ext: \".tsv\")) -> FILE(ext: \".csv\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default path: \"in/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source events: FILE(ext: \".tsv\", dims: [id])\n\
       product read_events: read_events(events)\n"
      [ (Check, []) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_extension_needs_a_dot_and_name_characters"
      "source x: FILE(ext: \".c$v\")\n"
      [
        ( Check,
          [ parses [ Ast.Syntax_error "expected an extension such as \".csv\" or \".nii.gz\"" ] ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_rule_ending_in_another_extension_is_literal_text"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \"\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       operation align: (input: FILE(Image, ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
      \    command:\n\
      \        align {input} {output}\n\
       operation fit: (input: FILE(Image, ext: \".raw\")) -> (weights: FILE(Weights, ext: \
       \".npz\"), quality: FILE(Metrics, ext: \".tar.gz\"))\n\
      \    command:\n\
      \        fit {input} {weights} {quality}\n\
       operation untyped: (input: FILE(ext: \".raw\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        untyped {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product copied: copy(raw)\n\
       product matrix: align(raw)\n\
      \    path: \"transforms/{id}\"\n\
       product weights, quality: fit(raw)\n\
       product note: untyped(raw)\n"
      [ (Check, []) ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ] ~texts:[]
      "a_dot_earlier_in_the_file_name_is_not_part_of_its_extension"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \"\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       operation align: (input: FILE(Image, ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
      \    command:\n\
      \        align {input} {output}\n\
       operation fit: (input: FILE(Image, ext: \".raw\")) -> (weights: FILE(Weights, ext: \
       \".npz\"), quality: FILE(Metrics, ext: \".tar.gz\"))\n\
      \    command:\n\
      \        fit {input} {weights} {quality}\n\
       operation untyped: (input: FILE(ext: \".raw\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        untyped {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product copied: copy(raw)\n\
       product matrix: align(raw)\n\
      \    path: \"transforms/{id}_acq-1.5T\"\n\
       product weights, quality: fit(raw)\n\
       product note: untyped(raw)\n"
      [ (Plan "data", [ at "jobs.1.outputs.output.path" "\"transforms/a_acq-1.5T.mat\"" ]) ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_default_rule_ending_in_another_extension_is_literal_text"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \".img\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       operation align: (input: FILE(Image, ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
      \    command:\n\
      \        align {input} {output}\n\
       operation fit: (input: FILE(Image, ext: \".raw\")) -> (weights: FILE(Weights, ext: \
       \".npz\"), quality: FILE(Metrics, ext: \".tar.gz\"))\n\
      \    command:\n\
      \        fit {input} {weights} {quality}\n\
       operation untyped: (input: FILE(ext: \".raw\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        untyped {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product copied: copy(raw)\n\
       product matrix: align(raw)\n\
       product weights, quality: fit(raw)\n\
       product note: untyped(raw)\n\
       product also: align(raw)\n"
      [ (Check, []) ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_stage_default_path_and_its_default_ext_are_independent"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       stage s:\n\
      \    default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
      \    default ext: \".txt\"\n\
      \    product copied: copy(raw)\n"
      [ (Check, []) ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_default_path_and_default_ext_that_agree_are_fine"
      "operation copy: (input: FILE(Image, ext: \".raw\")) -> FILE(Image, ext: \".img\")\n\
      \    command:\n\
      \        copy {input} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default ext: \".img\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product copied: copy(raw)\n"
      [ (Check, []) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_output_extension_is_checked_when_parsed"
      "operation f: () -> FILE(T, ext: \"mat.\")\n    command: f\n"
      [
        ( Check,
          [ parses [ Ast.Syntax_error "expected an extension such as \".csv\" or \".nii.gz\"" ] ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "a_default_ext_needs_a_dot"
      "default ext: \"img\"\n"
      [
        ( Check,
          [ parses [ Ast.Syntax_error "expected an extension such as \".csv\" or \".nii.gz\"" ] ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "default_ext_is_set_once"
      "default ext: \".csv\"\ndefault ext: \".txt\"\n"
      [
        ( Check,
          [
            parses
              [
                Ast.Syntax_error "`default ext` supplied twice; first supplied at line 1, column 9";
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "default_ext_is_set_once_in_a_stage"
      "stage s:\n    default ext: \".csv\"\nstage s:\n    default ext: \".txt\"\n"
      [
        ( Check,
          [
            parses
              [
                Ast.Syntax_error "`default ext` supplied twice; first supplied at line 2, column 13";
              ];
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ] ~texts:[] "a_recipe_cannot_set_ext"
      "operation read_raw: (x: FILE(ext: \".raw\")) -> FILE(ext: \"\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product read_raw: read_raw(raw)\n"
      [
        ( Recipe "pipeline: \"pipeline.spit\"\next: \".csv\"\n",
          [ fails [ "unknown recipe entry"; "ext" ] ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"Image" ~path:"in/{id}.raw" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ]
      ~texts:
        [
          ( "tools.spit",
            "operation align: (input: FILE(ext: \".raw\")) -> FILE(Transform, ext: \".mat\")\n\
            \    command:\n\
            \        align {input} {output}\n" );
        ]
      "an_imported_operation_brings_its_extension"
      "use tools: \"tools.spit\"\n\
      \    names: [align]\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(Image, ext: \".raw\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       product matrix: tools.align(raw)\n"
      [ (Plan "data", [ at "jobs.0.outputs.output.path" "\"out/matrix/id=a.mat\"" ]) ];
    test
      ~sources:[ source "raw" ~typ:"Raw" ~path:"" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "an_output_with_no_rule_is_an_error"
      "operation clean: (x: FILE(Raw, ext: \"\")) -> FILE(Clean, ext: \"\")\n\
      \    command:\n\
      \        clean {x} {output}\n\
       source raw: FILE(Raw, ext: \"\", dims: [id])\n\
       product cleaned: clean(raw)\n"
      [ (Check, [ problems [ Problem.Output_no_path_rule "cleaned" ] ]) ];
    test
      ~sources:[ source "raw" ~typ:"Raw" ~path:"" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_source_with_no_rule_waits_for_one"
      "operation clean: (x: FILE(Raw, ext: \"\")) -> FILE(Clean, ext: \".txt\")\n\
      \    command:\n\
      \        clean {x} {output}\n\
       source raw: FILE(Raw, ext: \"\", dims: [id])\n\
       product cleaned: clean(raw)\n\
      \    path: \"out/{id}\"\n"
      [ (Check, []) ];
    test
      ~sources:[ source "raw" ~typ:"Raw" ~path:"" [ "id" ] ]
      ~datasets:[] ~files:[ "in/a.raw" ] ~texts:[] "a_source_with_no_rule_is_an_error_when_planned"
      "operation clean: (x: FILE(Raw, ext: \"\")) -> FILE(Clean, ext: \".txt\")\n\
      \    command:\n\
      \        clean {x} {output}\n\
       source raw: FILE(Raw, ext: \"\", dims: [id])\n\
       product cleaned: clean(raw)\n\
      \    path: \"out/{id}\"\n"
      [ (Plan "data", [ problems [ Problem.Source_no_path_rule "raw" ] ]) ];
    test
      ~sources:[ source "unused" ~typ:"" ~path:"" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "an_unused_source_with_no_rule_is_fine"
      "source unused: FILE(ext: \"\", dims: [id])\n"
      [ (Check, []) ];
    test
      ~sources:[ source "unused" ~typ:"" ~path:"input/{id}/{missing}.txt" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_rule_naming_an_absent_dimension_is_an_error"
      "source unused: FILE(ext: \".txt\", dims: [id])\n    path: \"input/{id}/{missing}\"\n"
      [
        ( Check,
          [
            problems
              [ Problem.Absent_dimension { product = "unused"; dim = "missing"; own_rule = true } ];
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"raw/{id}.csv" [ "id"; "batch" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_rule_that_omits_a_dimension_is_an_error"
      "default path: \"{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(ext: \".csv\", dims: [id, batch])\n\
      \    path: \"raw/{id}\"\n"
      [ (Check, [ problems [ Problem.Omitted_dimension { product = "raw"; dim = "batch" } ] ]) ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "two_products_on_one_rule_cannot_be_told_apart"
      "operation clean: (input: FILE(ext: \".csv\")) -> FILE(ext: \".csv\")\n\
      \    command:\n\
      \        clean {input} {output}\n\
       default path: \"{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source raw: FILE(ext: \".csv\", dims: [id])\n\
       product cleaned: clean(raw)\n"
      [
        ( Check,
          [
            problems
              [ Problem.Same_path { first = "raw"; second = "cleaned"; path = "{ENTITIES()}.csv" } ];
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"raw/{id}.csv" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_default_naming_a_dimension_an_output_lacks_says_to_give_it_a_rule"
      "operation total: (raw: MANY(FILE(ext: \".csv\"))) -> FILE(Table, ext: \".csv\")\n\
      \    command:\n\
      \        tool {raw} {output}\n\
       default path: \"{PRODUCT()}/{id}\"\n\
       source raw: FILE(ext: \".csv\", dims: [id])\n\
      \    path: \"raw/{id}\"\n\
       product summary: total(raw[vary: [id]])\n"
      [
        ( Check,
          [
            problems
              [ Problem.Absent_dimension { product = "summary"; dim = "id"; own_rule = false } ];
          ] );
      ];
    test
      ~sources:
        [
          source "raw" ~typ:"" ~path:"out/{id}.csv" [ "id" ];
          source "extra" ~typ:"" ~path:"out/{batch}.csv" [ "batch" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "sources_on_their_own_rules_are_distinct"
      "source raw: FILE(ext: \".csv\", dims: [id])\n\
      \    path: \"out/{id}\"\n\
       source extra: FILE(ext: \".csv\", dims: [batch])\n\
      \    path: \"out/{batch}\"\n"
      [ (Check, []) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "in/01/a.txt"; "scripts/plot.py" ]
      ~texts:[] "a_default_naming_a_dimension_a_source_lacks_leaves_it_to_the_recipe"
      "operation plot: (raw: FILE(Text, ext: \".txt\"), script: FILE(Script, ext: \".py\")) -> \
       FILE(Figure, ext: \".png\")\n\
      \    command:\n\
      \        python {script} {raw} {output}\n\
       default path: \"out/sub-{sub}/{PRODUCT()}\"\n\
       source raw: FILE(Text, ext: \".txt\", dims: [sub])\n\
       source plotter: FILE(Script, ext: \".py\")\n\
       product fig: plot(raw, plotter)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    raw: \"in/{sub}/a\"\n\
            \    plotter: \"scripts/plot\"\n",
          [ jobs 1 ] );
        ( Recipe "pipeline: \"pipeline.spit\"\nroot: \"data\"\ninputs:\n    raw: \"in/{sub}/a\"\n",
          [ problems [ Problem.Source_no_path_rule "plotter" ] ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"A" ~path:"in/{stage}/{product}" [ "stage"; "product" ] ]
      ~datasets:[] ~files:[ "in/s/p" ] ~texts:[] "a_dimension_may_take_a_built_in_name"
      "operation copy: (a: FILE(A, ext: \"\")) -> FILE(A, ext: \"\")\n\
      \    command:\n\
      \        copy {a} {output}\n\
       default path: \"out/{STAGE()}/{PRODUCT()}/{stage}_{product}\"\n\
       source raw: FILE(A, ext: \"\", dims: [stage, product])\n\
      \    path: \"in/{stage}/{product}\"\n\
       stage prep:\n\
      \    product copied: copy(raw)\n"
      [ (Plan "data", [ at "jobs.0.outputs.output.path" "\"out/prep/copied/s_p\"" ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_unknown_built_in_is_an_error"
      "default path: \"{NAME()}\"\n"
      [ (Check, [ parses [ Ast.Invalid_pattern "`NAME` is not a path placeholder" ] ]) ];
    test
      ~sources:
        [ source "bold" ~typ:"Bold" ~path:"raw/{sub}/{ses}/{run}.nii" [ "sub"; "ses"; "run" ] ]
      ~datasets:[]
      ~files:[ "raw/01/01/1.nii"; "raw/01/01/2.nii" ]
      ~texts:[] "optional_groups_resolve_for_each_product"
      "operation mc: (x: FILE(Bold, ext: \".nii\")) -> FILE(Bold, ext: \".txt\")\n\
      \    command:\n\
      \        mc {x} {output}\n\
       operation average: (x: MANY(FILE(Bold, ext: \".txt\"))) -> FILE(Bold, ext: \".txt\")\n\
      \    command:\n\
      \        average {x} {output}\n\
       default path: \
       \"derivatives/sub-{sub}[/ses-{ses}]/sub-{sub}[_ses-{ses}][_run-{run}]_{PRODUCT()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"__\")\n\
       source bold: FILE(Bold, ext: \".nii\", dims: [sub, ses, run])\n\
      \    path: \"raw/{sub}/{ses}/{run}\"\n\
       product mc: mc(bold)\n\
       product avg: average(mc[vary: [run]])\n\
       product long: average(avg[vary: [ses]])\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.path"
              "[\"derivatives/sub-01/ses-01/sub-01_ses-01_run-1_mc.txt\",\"derivatives/sub-01/ses-01/sub-01_ses-01_run-2_mc.txt\",\"derivatives/sub-01/ses-01/sub-01_ses-01_avg.txt\",\"derivatives/sub-01/sub-01_long.txt\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_optional_group_names_a_placeholder"
      "default path: \"[literal]\"\n"
      [ (Check, [ parses [ Ast.Group_without_placeholder ] ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"" [] ]
      ~datasets:[] ~files:[] ~texts:[] "a_stage_outside_an_optional_group_needs_a_stage"
      "operation c: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command: cp {x} {output}\n\
       source s: FILE(ext: \".txt\")\n\
      \    path: \"s\"\n\
       product p: c(s)\n\
      \    path: \"{STAGE()}/{PRODUCT()}\"\n"
      [ (Check, [ problems [ Problem.Stage_outside_group "p" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "optional_groups_do_not_nest"
      "default path: \"out/[{ses}[{run}]]\"\n"
      [ (Check, [ parses [ Ast.Invalid_pattern "optional groups do not nest" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_optional_group_is_closed"
      "default path: \"{site}[/{day}\"\n"
      [ (Check, [ parses [ Ast.Invalid_pattern "unclosed optional group" ] ]) ];
    test
      ~sources:[ source "raw" ~typ:"" ~path:"" [ "ses" ] ]
      ~datasets:[] ~files:[] ~texts:[] "an_optional_group_names_a_dimension_some_product_has"
      "default path: \"out/[ses-{sess}]{PRODUCT()}\"\n\
       source raw: FILE(ext: \".txt\", dims: [ses])\n"
      [ (Check, [ problems [ Problem.Rule_unknown_dimension { product = "raw"; dim = "sess" } ] ]) ];
    test
      ~sources:[ source "singleton" ~typ:"" ~path:"" [] ]
      ~datasets:[] ~files:[ "out/singleton.txt" ] ~texts:[]
      "a_dimensionless_product_omits_an_optional_entities_group"
      "operation read_singleton: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default path: \"out/[{ENTITIES()}_]{PRODUCT()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"-\", separator: \"_\")\n\
       source singleton: FILE(ext: \".txt\")\n\
       product read_singleton: read_singleton(singleton)\n"
      [ (Plan "data", [ at "external_inputs.0.path" "\"out/singleton.txt\"" ]) ];
    test
      ~sources:[ source "singleton" ~typ:"" ~path:"out/{ENTITIES()}_{PRODUCT()}.txt" [] ]
      ~datasets:[] ~files:[] ~texts:[] "a_dimensionless_product_cannot_use_entities_outside_a_group"
      "default entities: ENTITY_FORMAT(assignment: \"-\", separator: \"_\")\n\
       source singleton: FILE(ext: \".txt\")\n\
      \    path: \"out/{ENTITIES()}_{PRODUCT()}\"\n"
      [ (Check, [ problems [ Problem.Entities_without_dimensions "singleton" ] ]) ];
    test
      ~sources:
        [
          source "image" ~typ:"" ~path:"" [ "sub"; "ses" ];
          source "metadata" ~typ:"" ~path:"" [ "sub" ];
        ]
      ~datasets:[]
      ~files:[ "in/sub-01/ses-02/sub-01_ses-02_image.txt"; "in/sub-01/sub-01_metadata.txt" ]
      ~texts:[] "discovery_uses_each_sources_resolved_groups_and_entities"
      "operation read_image: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation read_metadata: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default path: \"in/sub-{sub}[/ses-{ses}]/{ENTITIES()}_{PRODUCT()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"-\", separator: \"_\")\n\
       source image: FILE(ext: \".txt\", dims: [sub, ses])\n\
       source metadata: FILE(ext: \".txt\", dims: [sub])\n\
       product read_image: read_image(image)\n\
       product read_metadata: read_metadata(metadata)\n"
      [
        ( Plan "data",
          [
            has "external_inputs.*.entities" "{\"sub\":\"01\",\"ses\":\"02\"}";
            has "external_inputs.*.entities" "{\"sub\":\"01\"}";
          ] );
      ];
  ]
