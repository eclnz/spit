open Plan_support

let tests =
  [
    test
      ~sources:
        [
          source "result" ~typ:"Result" [ "site"; "run" ]; source "policy" ~typ:"Policy" [ "site" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "result[site=A,run=1]";
              "result[site=A,run=2]";
              "result[site=B,run=1]";
              "policy[site=A]";
              "policy[site=B]";
            ] );
        ]
      ~files:[] ~texts:[] "a_many_input_can_share_an_operation_with_single_inputs"
      "operation combine: (results: MANY(FILE(Result, ext: \".txt\")), policy: FILE(Policy, ext: \
       \".txt\")) -> FILE(Summary, ext: \".txt\")\n\
      \    command:\n\
      \        combine {results} {policy} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source result: FILE(Result, ext: \".txt\", dims: [site, run])\n\
      \    path: \"result/{site}/{run}\"\n\
       source policy: FILE(Policy, ext: \".txt\", dims: [site])\n\
      \    path: \"policy/{site}\"\n\
       product summary: combine(result[vary: [run]], policy)\n"
      [
        ( Plan "data",
          [
            jobs 2;
            at "jobs.0.inputs.results.#" "2";
            at "jobs.0.inputs.policy.0.entities" "{\"site\":\"A\"}";
            at "jobs.*.outputs.output.entities" "[{\"site\":\"A\"},{\"site\":\"B\"}]";
          ] );
      ];
    test
      ~sources:[ source "summary" ~typ:"Summary" [ "model"; "config" ] ]
      ~datasets:
        [
          ( "data",
            [
              "summary[model=b,config=1]"; "summary[model=a,config=10]"; "summary[model=a,config=2]";
            ] );
        ]
      ~files:[] ~texts:[] "one_aggregate_can_vary_two_dimensions_in_product_order"
      "operation leaderboard: (summaries: MANY(FILE(Summary, ext: \".txt\"), min: 3)) -> \
       FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        leaderboard {summaries} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source summary: FILE(Summary, ext: \".txt\", dims: [model, config])\n\
      \    path: \"summary/{model}/{config}\"\n\
       product overall: leaderboard(summary[vary: [model, config]])\n"
      [
        ( Plan "data",
          [
            jobs 1;
            at "jobs.0.inputs.summaries.*.entities"
              "[{\"model\":\"a\",\"config\":\"2\"},{\"model\":\"a\",\"config\":\"10\"},{\"model\":\"b\",\"config\":\"1\"}]";
            at "jobs.0.outputs.output.entities" "{}";
          ] );
      ];
    test
      ~sources:[ source "summary" ~typ:"Summary" [ "model"; "config" ] ]
      ~datasets:
        [
          ( "data",
            [
              "summary[model=b,config=1]"; "summary[model=a,config=10]"; "summary[model=a,config=2]";
            ] );
        ]
      ~files:[] ~texts:[] "two_varied_dimensions_may_be_written_in_either_order"
      "operation leaderboard: (summaries: MANY(FILE(Summary, ext: \".txt\"), min: 3)) -> \
       FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        leaderboard {summaries} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source summary: FILE(Summary, ext: \".txt\", dims: [model, config])\n\
      \    path: \"summary/{model}/{config}\"\n\
       product overall: leaderboard(summary[vary: [config, model]])\n"
      [ (Plan "data", [ jobs 1 ]) ];
    test
      ~sources:[ source "summary" ~typ:"Summary" [ "model"; "config" ] ]
      ~datasets:
        [
          ( "data",
            [
              "summary[model=b,config=1]"; "summary[model=a,config=10]"; "summary[model=a,config=2]";
            ] );
        ]
      ~files:[] ~texts:[] "a_collection_below_its_minimum_is_an_error"
      "operation leaderboard: (summaries: MANY(FILE(Summary, ext: \".txt\"), min: 4)) -> \
       FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        leaderboard {summaries} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source summary: FILE(Summary, ext: \".txt\", dims: [model, config])\n\
      \    path: \"summary/{model}/{config}\"\n\
       product overall: leaderboard(summary[vary: [model, config]])\n"
      [
        ( Plan "data",
          [
            problems
              [ Problem.Below_minimum { port = "summaries"; at = ""; count = 3; minimum = 4 } ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "vary_is_written_once_per_input"
      "product x: f(raw[vary: [day], vary: [site]])\n"
      [
        ( Check,
          [
            parses [ Ast.Syntax_error "`vary` supplied twice; first supplied at line 1, column 18" ];
          ] );
      ];
    test
      ~sources:[ source "summary" ~typ:"Summary" [ "model"; "config" ] ]
      ~datasets:
        [
          ( "data",
            [
              "summary[model=b,config=1]"; "summary[model=a,config=10]"; "summary[model=a,config=2]";
            ] );
        ]
      ~files:[] ~texts:[] "vary_names_a_dimension_once"
      "operation leaderboard: (summaries: MANY(FILE(Summary, ext: \".txt\"), min: 3)) -> \
       FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        leaderboard {summaries} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source summary: FILE(Summary, ext: \".txt\", dims: [model, config])\n\
      \    path: \"summary/{model}/{config}\"\n\
       product overall: leaderboard(summary[vary: [model, model]])\n"
      [
        ( Check,
          [ problems [ Problem.Selector_repeated { input = "summaries"; dims = [ "model" ] } ] ] );
      ];
    test
      ~sources:[ source "result" ~typ:"Result" [ "site"; "run" ] ]
      ~datasets:[ ("data", [ "result[site=A,run=1]"; "result[site=A,run=2]" ]) ]
      ~files:[] ~texts:[] "a_call_varies_run"
      "operation combine: (items: MANY(FILE(Result, ext: \".txt\"))) -> FILE(Summary, ext: \".txt\")\n\
      \    command:\n\
      \        combine {items} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source result: FILE(Result, ext: \".txt\", dims: [site, run])\n\
      \    path: \"result/{site}/{run}\"\n\
       product summary: combine(result[vary: [run]])\n"
      [
        ( Plan "data",
          [
            jobs 1;
            at "jobs.0.inputs.items.#" "2";
            at "jobs.0.outputs.output.entities" "{\"site\":\"A\"}";
          ] );
      ];
    test
      ~sources:[ source "result" ~typ:"Result" [ "site"; "model"; "config" ] ]
      ~datasets:
        [ ("data", [ "result[site=A,model=b,config=1]"; "result[site=A,model=a,config=2]" ]) ]
      ~files:[] ~texts:[] "a_call_varies_model_and_config"
      "operation combine: (items: MANY(FILE(Result, ext: \".txt\"))) -> FILE(Summary, ext: \".txt\")\n\
      \    command:\n\
      \        combine {items} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source result: FILE(Result, ext: \".txt\", dims: [site, model, config])\n\
      \    path: \"result/{site}/{model}/{config}\"\n\
       product summary: combine(result[vary: [model, config]])\n"
      [
        ( Plan "data",
          [
            jobs 1;
            at "jobs.0.inputs.items.#" "2";
            at "jobs.0.outputs.output.entities" "{\"site\":\"A\"}";
          ] );
      ];
    test
      ~sources:
        [
          source "result" ~typ:"Result" [ "site"; "run" ]; source "policy" ~typ:"Policy" [ "site" ];
        ]
      ~datasets:[ ("data", [ "result[site=A,run=1]"; "policy[site=B]" ]) ]
      ~files:[] ~texts:[] "a_single_input_of_an_aggregate_must_match_each_group"
      "operation combine: (results: MANY(FILE(Result, ext: \".txt\")), policy: FILE(Policy, ext: \
       \".txt\")) -> FILE(Summary, ext: \".txt\")\n\
      \    command:\n\
      \        combine {results} {policy} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source result: FILE(Result, ext: \".txt\", dims: [site, run])\n\
      \    path: \"result/{site}/{run}\"\n\
       source policy: FILE(Policy, ext: \".txt\", dims: [site])\n\
      \    path: \"policy/{site}\"\n\
       product summary: combine(result[vary: [run]], policy)\n"
      [
        ( Plan "data",
          [
            problems
              [ Problem.Missing_input { port = "policy"; operation = "combine"; at = "site=A" } ];
          ] );
      ];
    test
      ~sources:
        [
          source "result" ~typ:"Result" [ "site"; "run" ];
          source "policy" ~typ:"Policy" [ "site"; "run" ];
        ]
      ~datasets:[ ("data", []) ]
      ~files:[] ~texts:[] "a_single_input_may_not_have_the_varied_dimension"
      "operation combine: (results: MANY(FILE(Result, ext: \".txt\")), policy: FILE(Policy, ext: \
       \".txt\")) -> FILE(Summary, ext: \".txt\")\n\
      \    command:\n\
      \        combine {results} {policy} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source result: FILE(Result, ext: \".txt\", dims: [site, run])\n\
      \    path: \"result/{site}/{run}\"\n\
       source policy: FILE(Policy, ext: \".txt\", dims: [site, run])\n\
      \    path: \"policy/{site}/{run}\"\n\
       product summary: combine(result[vary: [run]], policy)\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Driver_lacks { input = "policy"; driver = Some "result"; dims = [ "run" ] };
              ];
          ] );
      ];
    test
      ~sources:[ source "runs" ~typ:"Run" [ "sub"; "run" ]; source "dims" ~typ:"Dims" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_missing_broadcast_suggests_the_input_and_dimension"
      "dimensions: [sub, run, d]\n\
       operation group_ica: (runs: MANY(FILE(Run, ext: \".txt\")), dims: FILE(Dims, ext: \
       \".txt\")) -> FILE(Summary, ext: \".txt\")\n\
      \    command:\n\
      \        group_ica {runs} {dims} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source runs: FILE(Run, ext: \".txt\", dims: [sub, run])\n\
      \    path: \"runs/{sub}/{run}\"\n\
       source dims: FILE(Dims, ext: \".txt\", dims: [d])\n\
      \    path: \"dims/{d}\"\n\
       product summary: group_ica(runs[vary: [run]], dims)\n"
      [
        ( Check,
          [
            problems
              [ Problem.Driver_lacks { input = "dims"; driver = Some "runs"; dims = [ "d" ] } ];
          ] );
      ];
    test
      ~sources:[ source "runs" ~typ:"Run" [ "sub"; "run" ]; source "dims" ~typ:"Dims" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "the_suggested_broadcast_is_accepted"
      "dimensions: [sub, run, d]\n\
       operation group_ica: (runs: MANY(FILE(Run, ext: \".txt\")), dims: FILE(Dims, ext: \
       \".txt\")) -> FILE(Summary, ext: \".txt\")\n\
      \    command:\n\
      \        group_ica {runs} {dims} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source runs: FILE(Run, ext: \".txt\", dims: [sub, run])\n\
      \    path: \"runs/{sub}/{run}\"\n\
       source dims: FILE(Dims, ext: \".txt\", dims: [d])\n\
      \    path: \"dims/{d}\"\n\
       product summary: group_ica(runs[vary: [run]], dims[each: [d]])\n"
      [ (Check, []) ];
    test
      ~sources:
        [
          source "height" ~typ:"Height" [ "region"; "tile" ];
          source "slope" ~typ:"Slope" [ "region"; "tile" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "height[region=a,tile=1]";
              "height[region=a,tile=2]";
              "height[region=b,tile=1]";
              "slope[region=a,tile=1]";
              "slope[region=a,tile=2]";
              "slope[region=b,tile=1]";
            ] );
        ]
      ~files:[] ~texts:[] "an_operation_can_collect_two_products_across_the_same_dimensions"
      "operation table: (heights: MANY(FILE(Height, ext: \".txt\")), slopes: MANY(FILE(Slope, ext: \
       \".txt\"))) -> FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        table {heights} {slopes} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source height: FILE(Height, ext: \".txt\", dims: [region, tile])\n\
      \    path: \"height/{region}/{tile}\"\n\
       source slope: FILE(Slope, ext: \".txt\", dims: [region, tile])\n\
      \    path: \"slope/{region}/{tile}\"\n\
       product summary: table(height[vary: [tile]], slope[vary: [tile]])\n"
      [
        ( Plan "data",
          [
            jobs 2;
            at "jobs.0.inputs.heights.*.entities.tile" "[\"1\",\"2\"]";
            at "jobs.0.inputs.slopes.*.entities.tile" "[\"1\",\"2\"]";
            at "jobs.*.outputs.output.entities" "[{\"region\":\"a\"},{\"region\":\"b\"}]";
          ] );
      ];
    test
      ~sources:
        [
          source "height" ~typ:"Height" [ "region"; "tile" ];
          source "slope" ~typ:"Slope" [ "region"; "tile" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "height[region=a,tile=1]";
              "height[region=a,tile=2]";
              "height[region=b,tile=1]";
              "slope[region=a,tile=1]";
              "slope[region=b,tile=1]";
            ] );
        ]
      ~files:[] ~texts:[] "collections_that_hold_different_artifacts_are_not_paired"
      "operation table: (heights: MANY(FILE(Height, ext: \".txt\")), slopes: MANY(FILE(Slope, ext: \
       \".txt\"))) -> FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        table {heights} {slopes} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source height: FILE(Height, ext: \".txt\", dims: [region, tile])\n\
      \    path: \"height/{region}/{tile}\"\n\
       source slope: FILE(Slope, ext: \".txt\", dims: [region, tile])\n\
      \    path: \"slope/{region}/{tile}\"\n\
       product summary: table(height[vary: [tile]], slope[vary: [tile]])\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.Parallel_members
                  { operation = "table"; holder = "heights"; other = "slopes"; member = "tile=2" };
              ];
          ] );
      ];
    test
      ~sources:
        [
          source "height" ~typ:"Height" [ "region"; "tile" ];
          source "slope" ~typ:"Slope" [ "region"; "tile" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "height[region=a,tile=1]";
              "height[region=a,tile=2]";
              "height[region=b,tile=1]";
              "slope[region=a,tile=1]";
              "slope[region=a,tile=2]";
              "slope[region=b,tile=1]";
            ] );
        ]
      ~files:[] ~texts:[] "collections_must_vary_over_the_same_dimensions"
      "operation table: (heights: MANY(FILE(Height, ext: \".txt\")), slopes: MANY(FILE(Slope, ext: \
       \".txt\"))) -> FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        table {heights} {slopes} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source height: FILE(Height, ext: \".txt\", dims: [region, tile])\n\
      \    path: \"height/{region}/{tile}\"\n\
       source slope: FILE(Slope, ext: \".txt\", dims: [region, tile])\n\
      \    path: \"slope/{region}/{tile}\"\n\
       product summary: table(height[vary: [tile]], slope[vary: [region, tile]])\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Parallel_vary
                  {
                    operation = "table";
                    first = "height";
                    first_dims = [ "tile" ];
                    other = "slope";
                    other_dims = [ "region"; "tile" ];
                  };
              ];
          ] );
      ];
    test
      ~sources:
        [
          source "height" ~typ:"Height" [ "region"; "tile" ];
          source "slope" ~typ:"Slope" [ "region"; "tile"; "band" ];
        ]
      ~datasets:[ ("data", []) ]
      ~files:[] ~texts:[] "paired_collections_must_have_the_same_dimensions"
      "operation table: (heights: MANY(FILE(Height, ext: \".txt\")), slopes: MANY(FILE(Slope, ext: \
       \".txt\"))) -> FILE(Table, ext: \".txt\")\n\
      \    command:\n\
      \        table {heights} {slopes} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source height: FILE(Height, ext: \".txt\", dims: [region, tile])\n\
      \    path: \"height/{region}/{tile}\"\n\
       source slope: FILE(Slope, ext: \".txt\", dims: [region, tile, band])\n\
      \    path: \"slope/{region}/{tile}/{band}\"\n\
       product summary: table(height[vary: [tile]], slope[vary: [tile]])\n"
      [ (Check, [ problems [ Problem.Parallel_dimensions "table" ] ]) ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "revision" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "signal[site=A,run=1]";
              "calibration[site=A,revision=1]";
              "calibration[site=A,revision=2]";
            ] );
        ]
      ~files:[] ~texts:[] "where_pins_a_dimension_the_driver_lacks"
      "operation apply: (data: FILE(Signal, ext: \".txt\"), calibration: FILE(Calibration, ext: \
       \".txt\")) -> FILE(Signal, ext: \".txt\")\n\
      \    command:\n\
      \        apply {data} {calibration} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, run])\n\
      \    path: \"signal/{site}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, revision])\n\
      \    path: \"calibration/{site}/{revision}\"\n\
       product calibrated: apply(signal, calibration[where: {revision: \"2\"}])\n"
      [
        ( Plan "data",
          [
            jobs 1;
            at "jobs.0.inputs.calibration.0.entities" "{\"site\":\"A\",\"revision\":\"2\"}";
            at "jobs.0.outputs.output.entities" "{\"site\":\"A\",\"run\":\"1\"}";
          ] );
      ];
    test
      ~sources:[ source "image" ~typ:"Image" [ "site"; "echo" ] ]
      ~datasets:[ ("data", [ "image[site=A,echo=1]"; "image[site=A,echo=2]" ]) ]
      ~files:[] ~texts:[] "where_filters_the_driver_and_removes_its_dimension_from_the_output"
      "operation keep: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        keep {image} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source image: FILE(Image, ext: \".txt\", dims: [site, echo])\n\
      \    path: \"image/{site}/{echo}\"\n\
       product first: keep(image[where: {echo: \"1\"}])\n"
      [ (Plan "data", [ at "jobs.*.outputs.output.entities" "[{\"site\":\"A\"}]" ]) ];
    test
      ~sources:[ source "frame" ~typ:"Frame" [ "subject"; "acq"; "run" ] ]
      ~datasets:
        [
          ( "data",
            [
              "frame[subject=a,acq=fast,run=1]";
              "frame[subject=a,acq=fast,run=2]";
              "frame[subject=a,acq=slow,run=1]";
            ] );
        ]
      ~files:[] ~texts:[] "selectors_combine_on_one_binding"
      "operation stack: (frames: MANY(FILE(Frame, ext: \".txt\"))) -> FILE(Stack, ext: \".txt\")\n\
      \    command:\n\
      \        stack {frames} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source frame: FILE(Frame, ext: \".txt\", dims: [subject, acq, run])\n\
      \    path: \"frame/{subject}/{acq}/{run}\"\n\
       product stacked: stack(frame[where: {acq: \"fast\"}, vary: [run]])\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.entities" "[{\"subject\":\"a\"}]";
            at "jobs.0.inputs.frames.#" "2";
          ] );
      ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "revision" ];
        ]
      ~datasets:[ ("data", [ "signal[site=A,run=1]"; "calibration[site=A,revision=1]" ]) ]
      ~files:[] ~texts:[] "same_matches_on_fewer_dimensions"
      "operation apply: (data: FILE(Signal, ext: \".txt\"), calibration: FILE(Calibration, ext: \
       \".txt\")) -> FILE(Signal, ext: \".txt\")\n\
      \    command:\n\
      \        apply {data} {calibration} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, run])\n\
      \    path: \"signal/{site}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, revision])\n\
      \    path: \"calibration/{site}/{revision}\"\n\
       product calibrated: apply(signal, calibration[same: [site]])\n"
      [ (Plan "data", [ jobs 1 ]) ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "revision" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "signal[site=A,run=1]";
              "calibration[site=A,revision=1]";
              "calibration[site=A,revision=2]";
            ] );
        ]
      ~files:[] ~texts:[] "same_requires_one_artifact"
      "operation apply: (data: FILE(Signal, ext: \".txt\"), calibration: FILE(Calibration, ext: \
       \".txt\")) -> FILE(Signal, ext: \".txt\")\n\
      \    command:\n\
      \        apply {data} {calibration} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, run])\n\
      \    path: \"signal/{site}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, revision])\n\
      \    path: \"calibration/{site}/{revision}\"\n\
       product calibrated: apply(signal, calibration[same: [site]])\n"
      [
        ( Plan "data",
          [
            problems [ Problem.Ambiguous_input { port = "calibration"; count = 2; at = "site=A" } ];
          ] );
      ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "revision" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "where_names_a_dimension_of_the_input"
      "operation apply: (data: FILE(Signal, ext: \".txt\"), calibration: FILE(Calibration, ext: \
       \".txt\")) -> FILE(Signal, ext: \".txt\")\n\
      \    command:\n\
      \        apply {data} {calibration} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, run])\n\
      \    path: \"signal/{site}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, revision])\n\
      \    path: \"calibration/{site}/{revision}\"\n\
       product calibrated: apply(signal, calibration[where: {visit: \"1\"}])\n"
      [
        ( Check,
          [ problems [ Problem.Selector_absent { input = "calibration"; dims = [ "visit" ] } ] ] );
      ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "revision" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "same_names_an_unpinned_dimension_of_the_input"
      "operation apply: (data: FILE(Signal, ext: \".txt\"), calibration: FILE(Calibration, ext: \
       \".txt\")) -> FILE(Signal, ext: \".txt\")\n\
      \    command:\n\
      \        apply {data} {calibration} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, run])\n\
      \    path: \"signal/{site}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, revision])\n\
      \    path: \"calibration/{site}/{revision}\"\n\
       product calibrated: apply(signal, calibration[same: [run]])\n"
      [
        (Check, [ problems [ Problem.Selector_absent { input = "calibration"; dims = [ "run" ] } ] ]);
      ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site"; "revision" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "vary_applies_to_many_inputs"
      "operation apply: (data: FILE(Signal, ext: \".txt\"), calibration: FILE(Calibration, ext: \
       \".txt\")) -> FILE(Signal, ext: \".txt\")\n\
      \    command:\n\
      \        apply {data} {calibration} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, run])\n\
      \    path: \"signal/{site}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site, revision])\n\
      \    path: \"calibration/{site}/{revision}\"\n\
       product calibrated: apply(signal[vary: [run]], calibration[where: {revision: \"1\"}])\n"
      [ (Check, [ problems [ Problem.Vary_needs_many "data" ] ]) ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station" ];
          source "model" ~typ:"Model" [ "scenario" ];
          source "parameters" ~typ:"Parameters" [ "scenario" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "reading[station=01]";
              "reading[station=02]";
              "model[scenario=base]";
              "model[scenario=high]";
              "parameters[scenario=base]";
              "parameters[scenario=high]";
            ] );
        ]
      ~files:[] ~texts:[] "each_runs_a_step_for_every_value_an_input_broadcasts"
      "dimensions: [station, scenario]\n\
       operation predict: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \
       \".txt\"), parameters: FILE(Parameters, ext: \".txt\")) -> FILE(Matrix, ext: \".txt\")\n\
      \    command:\n\
      \        predict {reading} {model} {parameters} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       source parameters: FILE(Parameters, ext: \".txt\", dims: [scenario])\n\
      \    path: \"parameters/{scenario}\"\n\
       product forecast: predict(reading, model[each: [scenario]], parameters)\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.entities"
              "[{\"station\":\"01\",\"scenario\":\"base\"},{\"station\":\"01\",\"scenario\":\"high\"},{\"station\":\"02\",\"scenario\":\"base\"},{\"station\":\"02\",\"scenario\":\"high\"}]";
            at "jobs.1.inputs.parameters.0.entities" "{\"scenario\":\"high\"}";
          ] );
      ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station" ];
          source "model" ~typ:"Model" [ "scenario" ];
          source "parameters" ~typ:"Parameters" [ "scenario" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "reading[station=01]";
              "reading[station=02]";
              "model[scenario=base]";
              "model[scenario=high]";
              "parameters[scenario=base]";
            ] );
        ]
      ~files:[] ~texts:[] "a_missing_broadcast_input_names_its_value"
      "dimensions: [station, scenario]\n\
       operation predict: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \
       \".txt\"), parameters: FILE(Parameters, ext: \".txt\")) -> FILE(Matrix, ext: \".txt\")\n\
      \    command:\n\
      \        predict {reading} {model} {parameters} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       source parameters: FILE(Parameters, ext: \".txt\", dims: [scenario])\n\
      \    path: \"parameters/{scenario}\"\n\
       product forecast: predict(reading, model[each: [scenario]], parameters)\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.Missing_input
                  { port = "parameters"; operation = "predict"; at = "scenario=high" };
              ];
          ] );
      ];
    test
      ~sources:[ source "reading" ~typ:"Series" [ "station" ]; source "seed" ~typ:"Seed" [ "rep" ] ]
      ~datasets:
        [ ("data", [ "reading[station=01]"; "seed[rep=1]"; "seed[rep=2]"; "seed[rep=10]" ]) ]
      ~files:[] ~texts:[] "a_broadcast_dimension_can_be_collected_again"
      "dimensions: [station, rep]\n\
       operation simulate: (reading: FILE(Series, ext: \".txt\"), seed: FILE(Seed, ext: \".txt\")) \
       -> FILE(Series, ext: \".txt\")\n\
      \    command:\n\
      \        simulate {reading} {seed} {output}\n\
       operation average: (items: MANY(FILE(Series, ext: \".txt\"))) -> FILE(Series, ext: \".txt\")\n\
      \    command:\n\
      \        average {items} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source seed: FILE(Seed, ext: \".txt\", dims: [rep])\n\
      \    path: \"seed/{rep}\"\n\
       product trial: simulate(reading, seed[each: [rep]])\n\
       product summary: average(trial[vary: [rep]])\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.entities"
              "[{\"station\":\"01\",\"rep\":\"1\"},{\"station\":\"01\",\"rep\":\"2\"},{\"station\":\"01\",\"rep\":\"10\"},{\"station\":\"01\"}]";
            at "jobs.3.inputs.items.#" "3";
          ] );
      ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station" ];
          source "model" ~typ:"Model" [ "scenario" ];
          source "parameters" ~typ:"Parameters" [ "scenario" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "reading[station=01]";
              "reading[station=02]";
              "model[scenario=base]";
              "model[scenario=high]";
              "parameters[scenario=base]";
              "parameters[scenario=high]";
            ] );
        ]
      ~files:[] ~texts:[] "each_names_an_unpinned_dimension"
      "dimensions: [station, scenario]\n\
       operation predict: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \
       \".txt\"), parameters: FILE(Parameters, ext: \".txt\")) -> FILE(Matrix, ext: \".txt\")\n\
      \    command:\n\
      \        predict {reading} {model} {parameters} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       source parameters: FILE(Parameters, ext: \".txt\", dims: [scenario])\n\
      \    path: \"parameters/{scenario}\"\n\
       product forecast: predict(reading, model[each: [station]], parameters)\n"
      [
        (Check, [ problems [ Problem.Selector_absent { input = "model"; dims = [ "station" ] } ] ]);
      ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station" ];
          source "model" ~typ:"Model" [ "scenario" ];
          source "parameters" ~typ:"Parameters" [ "scenario" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "reading[station=01]";
              "reading[station=02]";
              "model[scenario=base]";
              "model[scenario=high]";
              "parameters[scenario=base]";
              "parameters[scenario=high]";
            ] );
        ]
      ~files:[] ~texts:[] "each_cannot_follow_a_pin_of_its_dimension"
      "dimensions: [station, scenario]\n\
       operation predict: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \
       \".txt\"), parameters: FILE(Parameters, ext: \".txt\")) -> FILE(Matrix, ext: \".txt\")\n\
      \    command:\n\
      \        predict {reading} {model} {parameters} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       source parameters: FILE(Parameters, ext: \".txt\", dims: [scenario])\n\
      \    path: \"parameters/{scenario}\"\n\
       product forecast: predict(reading, model[where: {scenario: \"base\"}, each: [scenario]], \
       parameters)\n"
      [ (Check, [ problems [ Problem.Pinned_used { input = "model"; dims = [ "scenario" ] } ] ]) ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station" ];
          source "model" ~typ:"Model" [ "scenario" ];
          source "parameters" ~typ:"Parameters" [ "scenario" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "reading[station=01]";
              "reading[station=02]";
              "model[scenario=base]";
              "model[scenario=high]";
              "parameters[scenario=base]";
              "parameters[scenario=high]";
            ] );
        ]
      ~files:[] ~texts:[] "two_inputs_cannot_broadcast_one_dimension"
      "dimensions: [station, scenario]\n\
       operation predict: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \
       \".txt\"), parameters: FILE(Parameters, ext: \".txt\")) -> FILE(Matrix, ext: \".txt\")\n\
      \    command:\n\
      \        predict {reading} {model} {parameters} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       source parameters: FILE(Parameters, ext: \".txt\", dims: [scenario])\n\
      \    path: \"parameters/{scenario}\"\n\
       product forecast: predict(reading, model[each: [scenario]], parameters[each: [scenario]])\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Broadcast_twice { first = "model"; second = "parameters"; dim = "scenario" };
              ];
          ] );
      ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station" ];
          source "model" ~typ:"Model" [ "scenario" ];
          source "parameters" ~typ:"Parameters" [ "scenario" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "reading[station=01]";
              "reading[station=02]";
              "model[scenario=base]";
              "model[scenario=high]";
              "parameters[scenario=base]";
              "parameters[scenario=high]";
            ] );
        ]
      ~files:[] ~texts:[] "a_step_needs_an_input_that_drives_it"
      "dimensions: [station, scenario]\n\
       operation predict: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \
       \".txt\"), parameters: FILE(Parameters, ext: \".txt\")) -> FILE(Matrix, ext: \".txt\")\n\
      \    command:\n\
      \        predict {reading} {model} {parameters} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       source parameters: FILE(Parameters, ext: \".txt\", dims: [scenario])\n\
      \    path: \"parameters/{scenario}\"\n\
       product forecast: predict(reading[each: [station]], model[each: [scenario]], \
       parameters[same: [scenario]])\n"
      [
        ( Check,
          [ problems [ Problem.Broadcast_on_driver { driver = "parameters"; dim = "scenario" } ] ]
        );
      ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station" ];
          source "model" ~typ:"Model" [ "scenario" ];
          source "parameters" ~typ:"Parameters" [ "scenario" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "reading[station=01]";
              "reading[station=02]";
              "model[scenario=base]";
              "model[scenario=high]";
              "parameters[scenario=base]";
              "parameters[scenario=high]";
            ] );
        ]
      ~files:[] ~texts:[] "each_names_a_dimension_once"
      "dimensions: [station, scenario]\n\
       operation predict: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \
       \".txt\"), parameters: FILE(Parameters, ext: \".txt\")) -> FILE(Matrix, ext: \".txt\")\n\
      \    command:\n\
      \        predict {reading} {model} {parameters} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station])\n\
      \    path: \"reading/{station}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       source parameters: FILE(Parameters, ext: \".txt\", dims: [scenario])\n\
      \    path: \"parameters/{scenario}\"\n\
       product forecast: predict(reading, model[each: [scenario, scenario]], parameters)\n"
      [
        ( Check,
          [ problems [ Problem.Selector_repeated { input = "model"; dims = [ "scenario" ] } ] ] );
      ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station"; "scenario" ];
          source "model" ~typ:"Model" [ "scenario" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "a_driver_that_has_the_broadcast_dimension_is_an_error"
      "operation fit: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \".txt\")) -> \
       FILE(Series, ext: \".txt\")\n\
      \    command:\n\
      \        fit {reading} {model} {output}\n\
       operation stack: (items: MANY(FILE(Series, ext: \".txt\")), model: FILE(Model, ext: \
       \".txt\")) -> FILE(Stack, ext: \".txt\")\n\
      \    command:\n\
      \        stack {items} {model} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station, scenario])\n\
      \    path: \"reading/{station}/{scenario}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       product fitted: fit(reading, model[each: [scenario]])\n\
       product stacked: stack(fitted[vary: [scenario]], model[each: [scenario]])\n"
      [
        ( Check,
          [ problems [ Problem.Broadcast_on_driver { driver = "reading"; dim = "scenario" } ] ] );
      ];
    test
      ~sources:
        [
          source "reading" ~typ:"Series" [ "station"; "scenario" ];
          source "model" ~typ:"Model" [ "scenario" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "a_broadcast_cannot_restore_a_collected_dimension"
      "operation fit: (reading: FILE(Series, ext: \".txt\"), model: FILE(Model, ext: \".txt\")) -> \
       FILE(Series, ext: \".txt\")\n\
      \    command:\n\
      \        fit {reading} {model} {output}\n\
       operation stack: (items: MANY(FILE(Series, ext: \".txt\")), model: FILE(Model, ext: \
       \".txt\")) -> FILE(Stack, ext: \".txt\")\n\
      \    command:\n\
      \        stack {items} {model} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source reading: FILE(Series, ext: \".txt\", dims: [station, scenario])\n\
      \    path: \"reading/{station}/{scenario}\"\n\
       source model: FILE(Model, ext: \".txt\", dims: [scenario])\n\
      \    path: \"model/{scenario}\"\n\
       product fitted: fit(reading, model)\n\
       product stacked: stack(fitted[vary: [scenario]], model[each: [scenario]])\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Broadcast_restores
                  { input = "model"; dim = "scenario"; collector = "fitted" };
              ];
          ] );
      ];
    test
      ~sources:
        [
          source "signal" ~typ:"Signal" [ "site"; "run" ];
          source "calibration" ~typ:"Calibration" [ "site" ];
        ]
      ~datasets:
        [ ("data", [ "signal[site=A,run=1]"; "signal[site=A,run=2]"; "calibration[site=A]" ]) ]
      ~files:[] ~texts:[] "port_order_does_not_decide_the_driving_input"
      "operation apply: (calibration: FILE(Calibration, ext: \".txt\"), data: FILE(Signal, ext: \
       \".txt\")) -> FILE(Signal, ext: \".txt\")\n\
      \    command:\n\
      \        apply {calibration} {data} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [site, run])\n\
      \    path: \"signal/{site}/{run}\"\n\
       source calibration: FILE(Calibration, ext: \".txt\", dims: [site])\n\
      \    path: \"calibration/{site}\"\n\
       product calibrated: apply(calibration, signal)\n"
      [
        ( Plan "data",
          [ jobs 2; at "jobs.0.outputs.output.entities" "{\"site\":\"A\",\"run\":\"1\"}" ] );
      ];
    test
      ~sources:[ source "frame" ~typ:"Frame" [ "subject"; "run" ] ]
      ~datasets:
        [
          ( "data",
            [
              "frame[subject=s10,run=10]";
              "frame[subject=s10,run=2]";
              "frame[subject=s2,run=1]";
              "frame[subject=s10,run=1]";
            ] );
        ]
      ~files:[] ~texts:[] "collections_and_jobs_follow_natural_declared_order"
      "operation stack: (frames: MANY(FILE(Frame, ext: \".txt\"))) -> FILE(Stack, ext: \".txt\")\n\
      \    command:\n\
      \        stack {frames} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source frame: FILE(Frame, ext: \".txt\", dims: [subject, run])\n\
      \    path: \"frame/{subject}/{run}\"\n\
       product stacked: stack(frame[vary: [run]])\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.entities" "[{\"subject\":\"s2\"},{\"subject\":\"s10\"}]";
            at "jobs.1.inputs.frames.*.entities.run" "[\"1\",\"2\",\"10\"]";
          ] );
      ];
    test
      ~sources:
        [
          source "scan" ~typ:"Image" [ "session"; "subject"; "acquisition" ];
          source "signal" ~typ:"Signal" [ "session"; "subject" ];
        ]
      ~datasets:
        [
          ( "data",
            [
              "scan[session=10,subject=a,acquisition=fast]";
              "scan[session=2,subject=a,acquisition=fast]";
              "scan[session=1,subject=a,acquisition=slow]";
              "scan[session=20,subject=a,acquisition=slow]";
              "scan[session=1,subject=b,acquisition=fast]";
              "signal[session=2,subject=a]";
              "signal[session=10,subject=a]";
              "signal[session=1,subject=b]";
            ] );
        ]
      ~files:[] ~texts:[] "first_and_last_choose_from_each_ragged_group_after_filtering"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       operation compare: (signal: FILE(Signal, ext: \".txt\"), reference: FILE(Image, ext: \
       \".txt\")) -> FILE(Result, ext: \".txt\")\n\
      \    command:\n\
      \        compare {signal} {reference} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [session, subject, acquisition])\n\
      \    path: \"scan/{session}/{subject}/{acquisition}\"\n\
       source signal: FILE(Signal, ext: \".txt\", dims: [session, subject])\n\
      \    path: \"signal/{session}/{subject}\"\n\
       product baseline: copy(scan[first: session, where: {acquisition: \"fast\"}])\n\
       product comparison: compare(signal, scan[where: {acquisition: \"fast\"}, last: session])\n"
      [
        ( Plan "data",
          [
            at "jobs.*.outputs.output.product"
              "[\"baseline\",\"baseline\",\"comparison\",\"comparison\",\"comparison\"]";
            at "jobs.*.outputs.output.entities.subject" "[\"a\",\"b\",\"b\",\"a\",\"a\"]";
            at "jobs.2.outputs.output.entities.session" "\"1\"";
            at "jobs.4.outputs.output.entities.session" "\"10\"";
            at "jobs.0.inputs.image.0.entities.session" "\"2\"";
            at "jobs.1.inputs.image.0.entities.session" "\"1\"";
            at "jobs.2.inputs.reference.0.entities.session" "\"1\"";
            at "jobs.3.inputs.reference.0.entities.session" "\"10\"";
            at "jobs.4.inputs.reference.0.entities.session" "\"10\"";
          ] );
      ];
    test
      ~sources:[ source "scan" ~typ:"Image" [ "subject"; "session" ] ]
      ~datasets:
        [
          ("before", [ "scan[subject=a,session=2]" ]);
          ("after", [ "scan[subject=a,session=2]"; "scan[subject=a,session=10]" ]);
        ]
      ~files:[] ~texts:[] "adding_a_later_artifact_leaves_the_plan_unchanged"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [subject, session])\n\
      \    path: \"scan/{subject}/{session}\"\n\
       product baseline: copy(scan[first: session])\n\
       product result: copy(baseline)\n"
      [
        (Plan "before", [ at "jobs.0.inputs.image.0.path" "\"scan/a/2.txt\"" ]);
        (Plan "after", [ same "jobs" ]);
      ];
    test
      ~sources:[ source "scan" ~typ:"Image" [ "subject"; "session" ] ]
      ~datasets:
        [
          ( "data",
            [
              "scan[subject=a,session=10]"; "scan[subject=a,session=2]"; "scan[subject=b,session=1]";
            ] );
        ]
      ~files:[] ~texts:[] "a_body_can_select_from_its_callers_filtered_input"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       operation pick: (input: FILE(Image, ext: \".txt\")) -> (chosen: FILE(Image, ext: \".txt\"))\n\
      \    steps:\n\
      \        product chosen: copy(input[first: session])\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [subject, session])\n\
      \    path: \"scan/{subject}/{session}\"\n\
       product baseline: pick(scan[where: {subject: \"a\"}])\n\
       product result: copy(baseline)\n"
      [
        ( Plan "data",
          [
            jobs 2;
            at "jobs.*.outputs.output.entities" "[{},{}]";
            at "jobs.0.inputs.image.0.entities.session" "\"2\"";
          ] );
      ];
    test
      ~sources:[ source "scan" ~typ:"Image" [ "subject"; "session" ] ]
      ~datasets:
        [
          ( "data",
            [
              "scan[subject=a,session=10]"; "scan[subject=a,session=2]"; "scan[subject=b,session=1]";
            ] );
        ]
      ~files:[] ~texts:[] "a_body_input_takes_one_selector"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       operation pick: (input: FILE(Image, ext: \".txt\")) -> (chosen: FILE(Image, ext: \".txt\"))\n\
      \    steps:\n\
      \        product chosen: copy(input[first: session])\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [subject, session])\n\
      \    path: \"scan/{subject}/{session}\"\n\
       product baseline: pick(scan[last: session])\n\
       product result: copy(baseline)\n"
      [ (Check, [ problems [ Problem.Second_pick "image" ] ]) ];
    test
      ~sources:[ source "frame" ~typ:"Frame" [ "subject"; "run" ] ]
      ~datasets:
        [
          ("data", [ "frame[subject=a,run=1]"; "frame[subject=a,run=2]"; "frame[subject=b,run=1]" ]);
        ]
      ~files:[] ~texts:[] "min_rejects_a_collection_that_is_too_small"
      "operation stack: (frames: MANY(FILE(Frame, ext: \".txt\"), min: 2)) -> FILE(Stack, ext: \
       \".txt\")\n\
      \    command:\n\
      \        stack {frames} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source frame: FILE(Frame, ext: \".txt\", dims: [subject, run])\n\
      \    path: \"frame/{subject}/{run}\"\n\
       product stacked: stack(frame[vary: [run]])\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.Below_minimum { port = "frames"; at = "subject=b"; count = 1; minimum = 2 };
              ];
          ] );
      ];
    test
      ~sources:[ source "scan" ~typ:"Image" [ "subject"; "session" ] ]
      ~datasets:
        [
          ("before", [ "scan[subject=a,session=2]" ]);
          ("after", [ "scan[subject=a,session=2]"; "scan[subject=a,session=10]" ]);
        ]
      ~files:[] ~texts:[] "first_names_a_dimension_the_input_has"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [subject, session])\n\
      \    path: \"scan/{subject}/{session}\"\n\
       product baseline: copy(scan[first: missing])\n\
       product result: copy(baseline)\n"
      [
        (Check, [ problems [ Problem.Selector_absent { input = "image"; dims = [ "missing" ] } ] ]);
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "first_takes_one_dimension"
      "product x: f(raw[first: subject, session])\n"
      [ (Check, [ parses [ Ast.Syntax_error "expected `:`" ] ]) ];
    test
      ~sources:[ source "scan" ~typ:"Image" [ "subject"; "session" ] ]
      ~datasets:
        [
          ("before", [ "scan[subject=a,session=2]" ]);
          ("after", [ "scan[subject=a,session=2]"; "scan[subject=a,session=10]" ]);
        ]
      ~files:[] ~texts:[] "first_cannot_take_a_dimension_where_pins"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [subject, session])\n\
      \    path: \"scan/{subject}/{session}\"\n\
       product baseline: copy(scan[first: session, where: {session: \"2\"}])\n\
       product result: copy(baseline)\n"
      [ (Check, [ problems [ Problem.Pinned_used { input = "image"; dims = [ "session" ] } ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "first_and_last_conflict"
      "product x: f(raw[last: session, first: session])\n"
      [ (Check, [ parses [ Ast.Syntax_error "conflicting matching selections" ] ]) ];
    test
      ~sources:[ source "scan" ~typ:"Image" [ "subject"; "session" ] ]
      ~datasets:
        [
          ("before", [ "scan[subject=a,session=2]" ]);
          ("after", [ "scan[subject=a,session=2]"; "scan[subject=a,session=10]" ]);
        ]
      ~files:[] ~texts:[] "last_names_a_dimension_the_input_has"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [subject, session])\n\
      \    path: \"scan/{subject}/{session}\"\n\
       product baseline: copy(scan[last: missing])\n\
       product result: copy(baseline)\n"
      [
        (Check, [ problems [ Problem.Selector_absent { input = "image"; dims = [ "missing" ] } ] ]);
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "last_takes_one_dimension"
      "product x: f(raw[last: subject, session])\n"
      [ (Check, [ parses [ Ast.Syntax_error "expected `:`" ] ]) ];
    test
      ~sources:[ source "scan" ~typ:"Image" [ "subject"; "session" ] ]
      ~datasets:
        [
          ("before", [ "scan[subject=a,session=2]" ]);
          ("after", [ "scan[subject=a,session=2]"; "scan[subject=a,session=10]" ]);
        ]
      ~files:[] ~texts:[] "last_cannot_take_a_dimension_where_pins"
      "operation copy: (image: FILE(Image, ext: \".txt\")) -> FILE(Image, ext: \".txt\")\n\
      \    command:\n\
      \        copy {image} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source scan: FILE(Image, ext: \".txt\", dims: [subject, session])\n\
      \    path: \"scan/{subject}/{session}\"\n\
       product baseline: copy(scan[last: session, where: {session: \"2\"}])\n\
       product result: copy(baseline)\n"
      [ (Check, [ problems [ Problem.Pinned_used { input = "image"; dims = [ "session" ] } ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "last_is_not_repeated"
      "product x: f(raw[last: session, last: session])\n"
      [
        ( Check,
          [
            parses [ Ast.Syntax_error "`last` supplied twice; first supplied at line 1, column 18" ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "output_descriptions_reject_minimum_0"
      "operation f: (a: FILE(A, ext: \".txt\")) -> FILE(B, min: 2)\n    command: f\n"
      [ (Check, [ parses [ Ast.Syntax_error "unknown argument `min`" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "zero_minimum_is_rejected"
      "operation f: (xs: MANY(FILE(A, ext: \".txt\"), min: 0)) -> FILE(B)\n    command: f\n"
      [ (Check, [ parses [ Ast.Syntax_error "a collection minimum must be positive" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "minimum_belongs_to_many"
      "operation f: (a: FILE(A, ext: \".txt\", min: 2)) -> FILE(B)\n    command: f\n"
      [ (Check, [ parses [ Ast.Syntax_error "unknown argument `min`" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "a_collection_minimum_is_supplied_once"
      "operation f: (xs: MANY(FILE(A, ext: \".txt\"), min: 2, min: 3)) -> FILE(B)\n    command: f\n"
      [
        ( Check,
          [
            parses [ Ast.Syntax_error "`min` supplied twice; first supplied at line 1, column 46" ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "selection_is_not_a_port_description"
      "operation f: (xs: MANY(FILE(A, ext: \".txt\"), vary: [run])) -> FILE(B)\n    command: f\n"
      [ (Check, [ parses [ Ast.Syntax_error "unknown argument `vary`" ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "output_descriptions_reject_minimum_1"
      "operation f: (a: FILE(A, ext: \".txt\")) -> FILE(B, min: 2)\n    command: f\n"
      [ (Check, [ parses [ Ast.Syntax_error "unknown argument `min`" ] ]) ];
  ]
