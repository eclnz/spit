open Plan_support

let tests =
  [
    test
      ~sources:[ source "signal" ~typ:"Signal" [ "site"; "day"; "run" ] ]
      ~datasets:[ ("data", [ "signal[site=01,day=01,run=1]"; "signal[site=01,day=01,run=2]" ]) ]
      ~files:[] ~texts:[] "expands_one_to_one_over_two_runs"
      "operation denoise: (input: FILE(Signal, ext: \".txt\")) -> FILE(FilteredSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        denoise {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"signal/{site}/{day}/{run}\"\n\
       product denoised: denoise(signal)\n"
      [
        ( Plan "data",
          [
            jobs 2;
            at "jobs.*.outputs.output.product" "[\"denoised\",\"denoised\"]";
            at "jobs.*.outputs.output.entities.run" "[\"1\",\"2\"]";
          ] );
      ];
    test
      ~sources:
        [
          source "denoised" ~typ:"FilteredSignal" [ "site"; "day"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "day" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "denoised[site=01,day=01,run=1]";
              "denoised[site=01,day=01,run=2]";
              "calibration[site=01,day=01]";
            ] );
        ]
      ~files:[] ~texts:[] "reuses_less_specific_input_across_runs"
      "operation register: (moving: FILE(FilteredSignal, ext: \".txt\"), reference: \
       FILE(Calibration, ext: \".txt\")) -> FILE(AlignedSignal, ext: \".txt\")\n\
      \    command:\n\
      \        align {moving} {reference} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source denoised: FILE(FilteredSignal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"denoised/{site}/{day}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, day])\n\
      \    path: \"calibration/{site}/{day}\"\n\
       product registered: register(denoised, calibration)\n"
      [
        ( Plan "data",
          [
            jobs 2;
            at "jobs.*.inputs.reference.0.path"
              "[\"calibration/01/01.txt\",\"calibration/01/01.txt\"]";
            at "jobs.*.outputs.output.entities.run" "[\"1\",\"2\"]";
          ] );
      ];
    test
      ~sources:
        [
          source "denoised" ~typ:"FilteredSignal" [ "site"; "day"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "day" ];
        ]
      ~datasets:[ ("data", [ "denoised[site=01,day=02,run=1]"; "calibration[site=01,day=01]" ]) ]
      ~files:[] ~texts:[] "reports_missing_input"
      "operation register: (moving: FILE(FilteredSignal, ext: \".txt\"), reference: \
       FILE(Calibration, ext: \".txt\")) -> FILE(AlignedSignal, ext: \".txt\")\n\
      \    command:\n\
      \        align {moving} {reference} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source denoised: FILE(FilteredSignal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"denoised/{site}/{day}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, day])\n\
      \    path: \"calibration/{site}/{day}\"\n\
       product registered: register(denoised, calibration)\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.Missing_input
                  { port = "reference"; operation = "register"; at = "site=01,day=02" };
              ];
          ] );
      ];
    test
      ~sources:
        [
          source "denoised" ~typ:"FilteredSignal" [ "site"; "day"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "day"; "mode" ];
        ]
      ~datasets:[ ("data", []) ]
      ~files:[] ~texts:[] "rejects_an_input_with_dimensions_the_driver_lacks"
      "operation register: (moving: FILE(FilteredSignal, ext: \".txt\"), reference: \
       FILE(Calibration, ext: \".txt\")) -> FILE(AlignedSignal, ext: \".txt\")\n\
      \    command:\n\
      \        align {moving} {reference} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source denoised: FILE(FilteredSignal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"denoised/{site}/{day}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, day, mode])\n\
      \    path: \"calibration/{site}/{day}/{mode}\"\n\
       product registered: register(denoised, calibration)\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Driver_lacks
                  { input = "calibration"; driver = Some "denoised"; dims = [ "mode" ] };
              ];
          ] );
      ];
    test
      ~sources:
        [
          source "denoised" ~typ:"FilteredSignal" [ "site"; "day"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "day" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "denoised[site=01,day=01,run=1]";
              "denoised[site=01,day=01,run=2]";
              "calibration[site=01,day=01]";
            ] );
        ]
      ~files:[] ~texts:[] "checks_types_before_expansion"
      "operation register: (moving: FILE(FilteredSignal, ext: \".txt\"), reference: \
       FILE(Calibration, ext: \".txt\")) -> FILE(AlignedSignal, ext: \".txt\")\n\
      \    command:\n\
      \        align {moving} {reference} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source denoised: FILE(FilteredSignal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"denoised/{site}/{day}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, day])\n\
      \    path: \"calibration/{site}/{day}\"\n\
       product registered: register(denoised, denoised)\n"
      [ (Check, [ problems [ Problem.Type_mismatch "reference" ] ]) ];
    test
      ~sources:[ source "registered" ~typ:"AlignedSignal" [ "site"; "day"; "run" ] ]
      ~datasets:
        [
          ( "data",
            [
              "registered[site=01,day=01,run=1]";
              "registered[site=01,day=01,run=2]";
              "registered[site=02,day=01,run=1]";
              "registered[site=02,day=01,run=2]";
            ] );
        ]
      ~files:[] ~texts:[] "aggregates_each_fixed_dimension_group"
      "operation mean: (input: MANY(FILE(AlignedSignal, ext: \".txt\"))) -> FILE(MeanSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        average {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source registered: FILE(AlignedSignal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"registered/{site}/{day}/{run}\"\n\
       product mean_signal: mean(registered[vary: [run]])\n"
      [
        ( Plan "data",
          [
            jobs 2;
            at "jobs.*.inputs.input.#" "[2,2]";
            at "jobs.*.outputs.output.entities"
              "[{\"site\":\"01\",\"day\":\"01\"},{\"site\":\"02\",\"day\":\"01\"}]";
          ] );
      ];
    test
      ~sources:[ source "a" ~typ:"A" [ "site"; "run" ]; source "b" ~typ:"B" [ "site"; "echo" ] ]
      ~datasets:[] ~files:[] ~texts:[] "rejects_an_accidental_cartesian_product"
      "operation combine: (a: FILE(A, ext: \".txt\"), b: FILE(B, ext: \".txt\")) -> FILE(C, ext: \
       \".txt\")\n\
      \    command:\n\
      \        join {a} {b} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source a: FILE(A, ext: \".txt\", dims: [site, run])\n\
      \    path: \"a/{site}/{run}\"\n\
       source b: FILE(B, ext: \".txt\", dims: [site, echo])\n\
      \    path: \"b/{site}/{echo}\"\n\
       product c: combine(a, b)\n"
      [
        ( Check,
          [
            problems [ Problem.Driver_lacks { input = "b"; driver = Some "a"; dims = [ "echo" ] } ];
          ] );
      ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "day"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "day" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "signal[site=01,day=01,run=1]";
              "signal[site=01,day=01,run=2]";
              "calibration[site=01,day=01]";
            ] );
        ]
      ~files:[] ~texts:[] "tracks_dependencies_through_a_pipeline"
      "operation denoise: (input: FILE(Signal, ext: \".txt\")) -> FILE(FilteredSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        denoise {input} {output}\n\
       operation register: (moving: FILE(FilteredSignal, ext: \".txt\"), reference: \
       FILE(Calibration, ext: \".txt\")) -> FILE(AlignedSignal, ext: \".txt\")\n\
      \    command:\n\
      \        align {moving} {reference} {output}\n\
       operation mean: (input: MANY(FILE(AlignedSignal, ext: \".txt\"))) -> FILE(MeanSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        average {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"signal/{site}/{day}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, day])\n\
      \    path: \"calibration/{site}/{day}\"\n\
       product denoised: denoise(signal)\n\
       product registered: register(denoised, calibration)\n\
       product mean_signal: mean(registered[vary: [run]])\n"
      [
        ( Plan "data",
          [
            jobs 5;
            at "jobs.*.operation" "[\"denoise\",\"denoise\",\"register\",\"register\",\"mean\"]";
            at "jobs.*.depends_on" "[[],[],[1],[2],[3,4]]";
            at "jobs.4.inputs.input.*.entities.run" "[\"1\",\"2\"]";
            at "jobs.4.outputs.output.entities" "{\"site\":\"01\",\"day\":\"01\"}";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"A" [ "site" ] ]
      ~datasets:[] ~files:[] ~texts:[] "catches_a_product_cycle"
      "operation copy: (input: FILE(A, ext: \".txt\")) -> FILE(A, ext: \".txt\")\n\
      \    command:\n\
      \        cp {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source raw: FILE(A, ext: \".txt\", dims: [site])\n\
      \    path: \"raw/{site}\"\n\
       product a: copy(b)\n\
       product b: copy(a)\n"
      [ (Check, [ problems [ Problem.Cycle ] ]) ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "day"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "day" ];
        ]
      ~datasets:
        [
          ("one", [ "signal[site=01,day=01,run=1]"; "calibration[site=01,day=01]" ]);
          ( "two",
            [
              "signal[site=01,day=01,run=1]";
              "signal[site=01,day=01,run=2]";
              "calibration[site=01,day=01]";
            ] );
        ]
      ~files:[] ~texts:[] "the_dataset_changes_the_job_count_and_not_the_pipeline"
      "operation denoise: (input: FILE(Signal, ext: \".txt\")) -> FILE(FilteredSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        denoise {input} {output}\n\
       operation register: (moving: FILE(FilteredSignal, ext: \".txt\"), reference: \
       FILE(Calibration, ext: \".txt\")) -> FILE(AlignedSignal, ext: \".txt\")\n\
      \    command:\n\
      \        align {moving} {reference} {output}\n\
       operation mean: (input: MANY(FILE(AlignedSignal, ext: \".txt\"))) -> FILE(MeanSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        average {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"signal/{site}/{day}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, day])\n\
      \    path: \"calibration/{site}/{day}\"\n\
       product denoised: denoise(signal)\n\
       product registered: register(denoised, calibration)\n\
       product mean_signal: mean(registered[vary: [run]])\n"
      [ (Plan "one", [ jobs 3 ]); (Plan "two", [ jobs 5 ]) ];
    test
      ~sources:[ source "raw" ~typ:"" [ "site"; "run" ] ]
      ~datasets:[ ("data", [ "raw[site=01,run=2]"; "raw[site=01,run=1]" ]) ]
      ~files:[] ~texts:[] "named_ports_and_the_aggregate_shape_are_checked"
      "operation combine: (runs: MANY(FILE(ext: \".txt\"))) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cat {runs} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source raw: FILE(ext: \".txt\", dims: [site, run])\n\
      \    path: \"raw/{site}/{run}\"\n\
       product result: combine(raw[vary: [run]])\n"
      [
        ( Plan "data",
          [
            jobs 1;
            at "jobs.0.inputs.runs.*.entities.run" "[\"1\",\"2\"]";
            at "jobs.0.outputs.output.entities" "{\"site\":\"01\"}";
          ] );
      ];
    test
      ~sources:[ source "raw" ~typ:"Mean" [ "site"; "run" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_many_input_names_its_dimensions_at_the_call"
      "operation combine: (runs: MANY(FILE(Mean, ext: \".txt\"))) -> FILE(Mean, ext: \".txt\")\n\
      \    command:\n\
      \        cat {runs} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source raw: FILE(Mean, ext: \".txt\", dims: [site, run])\n\
      \    path: \"raw/{site}/{run}\"\n\
       product result: combine(raw)\n"
      [ (Check, [ problems [ Problem.Many_selectors "runs" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "a_misspelled_input_fails_without_data"
      "operation clean: (table: FILE(Table, ext: \".txt\")) -> FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        clean {table} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source raw: FILE(Table, ext: \".txt\", dims: [id])\n\
      \    path: \"raw/{id}\"\n\
       product cleaned: clean(rwa)\n"
      [ (Check, [ problems [ Problem.Unknown_input "rwa" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "a_type_mismatch_fails_without_data"
      "operation clean: (table: FILE(Table, ext: \".txt\")) -> FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        clean {table} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source raw: FILE(Table, ext: \".txt\", dims: [id])\n\
      \    path: \"raw/{id}\"\n\
       source other: FILE(Other, ext: \".txt\", dims: [id])\n\
      \    path: \"other/{id}\"\n\
       product cleaned: clean(other)\n"
      [ (Check, [ problems [ Problem.Type_mismatch "table" ] ]) ];
    test
      ~sources:[ source "signal" ~typ:"Signal" [ "site"; "day"; "run" ] ]
      ~datasets:[] ~files:[] ~texts:[] "independent_errors_are_each_reported_once"
      "operation denoise: (input: FILE(Signal, ext: \".txt\")) -> FILE(FilteredSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        denoise {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"signal/{site}/{day}/{run}\"\n\
       product first: denoise(sgnal)\n\
       product second: denoise(signl)\n"
      [ (Check, [ problems [ Problem.Unknown_input "sgnal"; Problem.Unknown_input "signl" ] ]) ];
    test
      ~sources:[ source "signal" ~typ:"Signal" [ "site"; "day"; "run" ] ]
      ~datasets:[] ~files:[] ~texts:[] "the_readers_of_a_failed_step_are_not_reported_again"
      "operation denoise: (input: FILE(Signal, ext: \".txt\")) -> FILE(FilteredSignal, ext: \
       \".txt\")\n\
      \    command:\n\
      \        denoise {input} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, day, run])\n\
      \    path: \"signal/{site}/{day}/{run}\"\n\
       product first: missing(signal)\n\
       product second: denoise(first)\n\
       product third: denoise(second)\n"
      [ (Check, [ problems [ Problem.Unknown_operation "missing" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[]
      "syntax_errors_on_separate_lines_are_reported_together" "product a: f(]\nproduct b: g(]\n"
      [
        ( Check,
          [
            parses
              [
                Ast.Syntax_error "mismatched closing delimiter";
                Ast.Syntax_error "mismatched closing delimiter";
              ];
          ] );
      ];
  ]
