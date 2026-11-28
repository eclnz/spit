open Plan_support

let tests =
  [
    test
      ~sources:[ source "log" ~typ:"" ~path:"logs/{server}/{date}.log" [ "server"; "date" ] ]
      ~datasets:[]
      ~files:
        [
          "logs/web1/2026-09-01.log";
          "logs/web1/2026-09-02.log";
          "logs/web2/2026-09-01.log";
          "logs/web1/notes.log";
          "logs/web2/readme.log";
          "logs/web1/2026-9-1.log";
          "logs/web1/20260901.log";
          "logs/web1/2026-09-01-final.log";
          "logs/web1/2026_09_02.log";
          "logs/web1/2026-02-30.log";
          "logs/web1/2026-09-01.log.gz";
          "logs/README.txt";
        ]
      ~texts:[] "a_rule_without_a_shape_reads_every_name"
      "operation read_log: (x: FILE(ext: \".log\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source log: FILE(ext: \".log\", dims: [server, date])\n\
      \    path: \"logs/{server}/{date}\"\n\
       product read_log: read_log(log)\n"
      [
        ( Plan "data",
          [
            at "external_inputs.#" "10";
            has "external_inputs.*.entities" "{\"server\":\"web1\",\"date\":\"notes\"}";
            has "external_inputs.*.entities" "{\"server\":\"web1\",\"date\":\"2026-09-01-final\"}";
          ] );
      ];
    test
      ~sources:[ source "log" ~typ:"" ~path:"logs/{server}/{DATE(date)}.log" [ "server"; "date" ] ]
      ~datasets:[]
      ~files:
        [
          "logs/web1/2026-09-01.log";
          "logs/web1/2026-09-02.log";
          "logs/web2/2026-09-01.log";
          "logs/web1/notes.log";
          "logs/web2/readme.log";
          "logs/web1/2026-9-1.log";
          "logs/web1/20260901.log";
          "logs/web1/2026-09-01-final.log";
          "logs/web1/2026_09_02.log";
          "logs/web1/2026-02-30.log";
          "logs/web1/2026-09-01.log.gz";
          "logs/README.txt";
        ]
      ~texts:[] "a_date_shape_reads_only_real_dates"
      "operation read_log: (x: FILE(ext: \".log\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source log: FILE(ext: \".log\", dims: [server, date])\n\
      \    path: \"logs/{server}/{DATE(date)}\"\n\
       product read_log: read_log(log)\n"
      [
        ( Plan "data",
          [
            at "external_inputs.*.path"
              "[\"logs/web1/2026-09-01.log\",\"logs/web1/2026-09-02.log\",\"logs/web2/2026-09-01.log\"]";
          ] );
      ];
    test
      ~sources:[ source "log" ~typ:"" ~path:"logs/{server}/{DATE(date)}.log" [ "server"; "date" ] ]
      ~datasets:[]
      ~files:
        [
          "logs/web1/2026-09-01.log";
          "logs/web1/2026-09-02.log";
          "logs/web2/2026-09-01.log";
          "logs/web1/notes.log";
          "logs/web2/readme.log";
          "logs/web1/2026-9-1.log";
          "logs/web1/20260901.log";
          "logs/web1/2026-09-01-final.log";
          "logs/web1/2026_09_02.log";
          "logs/web1/2026-02-30.log";
          "logs/web1/2026-09-01.log.gz";
          "logs/README.txt";
        ]
      ~texts:[] ~gap:"the unmatched-file report waits for #418 to settle `spit inputs`"
      "a_file_failing_the_shape_is_counted_as_unmatched"
      "operation read_log: (x: FILE(ext: \".log\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source log: FILE(ext: \".log\", dims: [server, date])\n\
      \    path: \"logs/{server}/{DATE(date)}\"\n\
       product read_log: read_log(log)\n"
      [ (Plan "data", [ at "unmatched.#" "9" ]) ];
    test
      ~sources:[ source "log" ~typ:"" ~path:"logs/{server}/{DATE(date)}.log" [ "server"; "date" ] ]
      ~datasets:[] ~files:[ "logs/web1/notes.log" ] ~texts:[]
      ~gap:"nearest-file hints are ported with missed_sources"
      "the_nearest_file_shows_the_rule_with_its_shape"
      "operation read_log: (x: FILE(ext: \".log\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source log: FILE(ext: \".log\", dims: [server, date])\n\
      \    path: \"logs/{server}/{DATE(date)}\"\n\
       product read_log: read_log(log)\n"
      [
        ( Plan "data",
          [
            fails
              [
                "after `logs/web1/`, the file has `notes.log` where the rule has `{DATE(date)}.log`";
              ];
          ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DATE(date)}-{DIGITS(run)}.txt" [ "date"; "run" ] ]
      ~datasets:[]
      ~files:[ "in/2026-09-01-3.txt"; "in/2026-09-01-x.txt" ]
      ~texts:[] "adjacent_placeholders_split_where_a_fixed_shape_ends"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [date, run])\n\
      \    path: \"in/{DATE(date)}-{DIGITS(run)}\"\n\
       product read_s: read_s(s)\n"
      [
        ( Plan "data",
          [ at "external_inputs.*.entities" "[{\"date\":\"2026-09-01\",\"run\":\"3\"}]" ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{YEAR(year)}{DIGITS(n)}.txt" [ "year"; "n" ] ]
      ~datasets:[]
      ~files:[ "in/202401.txt"; "in/2124.txt" ]
      ~texts:[] "a_year_then_digits_need_no_separator"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [year, n])\n\
      \    path: \"in/{YEAR(year)}{DIGITS(n)}\"\n\
       product read_s: read_s(s)\n"
      [ (Plan "data", [ at "external_inputs.*.entities" "[{\"year\":\"2024\",\"n\":\"01\"}]" ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"sub-{DIGITS(sub)}_T1w.nii" [ "sub" ] ]
      ~datasets:[]
      ~files:[ "sub-01_T1w.nii"; "sub-ab_T1w.nii"; "sub-01-02_T1w.nii" ]
      ~texts:[] "a_shape_applies_to_part_of_a_name"
      "operation read_s: (x: FILE(ext: \".nii\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".nii\", dims: [sub])\n\
      \    path: \"sub-{DIGITS(sub)}_T1w\"\n\
       product read_s: read_s(s)\n"
      [ (Plan "data", [ at "external_inputs.*.entities" "[{\"sub\":\"01\"}]" ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"{DIGITS(id)}/{id}.txt" [ "id" ] ]
      ~datasets:[]
      ~files:[ "7/7.txt"; "a/a.txt"; "7/8.txt" ]
      ~texts:[] "a_dimension_written_twice_keeps_its_shape_in_both_places"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"{DIGITS(id)}/{id}\"\n\
       product read_s: read_s(s)\n"
      [ (Plan "data", [ at "external_inputs.*.entities" "[{\"id\":\"7\"}]" ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"r/run-{DIGITS(run)}.txt" [ "run" ] ]
      ~datasets:[] ~files:[ "r/run-007.txt" ] ~texts:[] "a_leading_zero_is_kept"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [run])\n\
      \    path: \"r/run-{DIGITS(run)}\"\n\
       product read_s: read_s(s)\n"
      [ (Plan "data", [ at "external_inputs.*.entities" "[{\"run\":\"007\"}]" ]) ];
    test
      ~sources:
        [
          source "dated" ~typ:"" ~path:"logs/{DATE(date)}.log" [ "date" ];
          source "named" ~typ:"" ~path:"logs/{name}.log" [ "name" ];
        ]
      ~datasets:[] ~files:[ "logs/2026-09-01.log" ] ~texts:[]
      "two_rules_that_both_read_a_file_still_conflict"
      "operation read_dated: (x: FILE(ext: \".log\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation read_named: (x: FILE(ext: \".log\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source dated: FILE(ext: \".log\", dims: [date])\n\
      \    path: \"logs/{DATE(date)}\"\n\
       source named: FILE(ext: \".log\", dims: [name])\n\
      \    path: \"logs/{name}\"\n\
       product read_dated: read_dated(dated)\n\
       product read_named: read_named(named)\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.Claimed_twice
                  { path = "logs/2026-09-01.log"; first = "dated"; second = "named" };
              ];
          ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"" [ "day" ] ]
      ~datasets:[]
      ~files:[ "2026-09-01/a.txt"; "old/b.txt"; "2026-09-02/a.txt" ]
      ~texts:[] "a_recipe_rule_takes_a_shape"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [day])\n\
       product read_s: read_s(s)\n"
      [
        ( Recipe "pipeline: \"pipeline.spit\"\nroot: \"data\"\ninputs:\n    s: \"{DATE(day)}/a\"\n",
          [ at "external_inputs.*.entities" "[{\"day\":\"2026-09-01\"},{\"day\":\"2026-09-02\"}]" ]
        );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"{DATE(day)}/a.txt" [ "day" ] ]
      ~datasets:[]
      ~files:[ "2026-09-01/a.txt"; "old/b.txt" ]
      ~texts:[] "a_discover_rule_takes_a_shape"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [day])\n\
      \    path: \"{DATE(day)}/a\"\n\
       product read_s: read_s(s)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\nroot: \"data\"\ninputs:\n    contexts: \"{DATE(day)}\"\n",
          [ jobs 1 ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{d:dat}.txt" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "an_unknown_shape_is_an_error"
      "source log: FILE(ext: \".txt\", dims: [d])\n    path: \"{DAT(d)}\"\n"
      [ (Check, [ parses [ Ast.Invalid_pattern "`DAT` is not a path placeholder" ] ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DIGITS(d)}.txt" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_shape_takes_a_dimension"
      "source log: FILE(ext: \".txt\")\n    path: \"{DATE(PRODUCT())}\"\n"
      [ (Check, [ parses [ Ast.Invalid_pattern "DATE takes one dimension" ] ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DATE(d)}/{YEAR(d)}.txt" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "one_dimension_has_one_shape"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [d])\n\
      \    path: \"in/{DATE(d)}/{YEAR(d)}\"\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Two_shapes { product = "s"; dim = "d"; first = Ast.Date; second = Ast.Year };
              ];
          ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DIGITS(a)}{DIGITS(b)}.txt" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[] "two_open_shapes_need_text_between"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n\
      \    path: \"in/{DIGITS(a)}{DIGITS(b)}\"\n"
      [ (Check, [ problems [ Problem.Touching_shapes { product = "s"; dropped = false } ] ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{d}.txt" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_shape_on_an_output_is_an_error"
      "operation f: (s: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        f {s} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [d])\n\
      \    path: \"in/{d}\"\n\
       product o: f(s)\n\
      \    path: \"out/{DIGITS(d)}\"\n"
      [ (Check, [ problems [ Problem.Shape_on_output "o" ] ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{d}.txt" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_shape_in_a_default_path_names_the_rule_to_write"
      "operation f: (s: FILE(ext: \".txt\")) -> FILE(ext: \"\")\n\
      \    command:\n\
      \        f {s} {output}\n\
       default path: \"out/{PRODUCT()}/{DIGITS(d)}\"\n\
       source s: FILE(ext: \".txt\", dims: [d])\n\
      \    path: \"in/{d}\"\n\
       product o: f(s)\n"
      [ (Check, [ problems [ Problem.Shape_in_default ] ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DIGITS(d)}.txt" [ "d" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_shape_in_a_source_rule_beside_a_default_path_is_fine"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [d])\n\
      \    path: \"in/{DIGITS(d)}\"\n"
      [ (Check, []) ];
    test
      ~sources:
        [
          source "a" ~typ:"" ~path:"in/{DATE(d)}.log" [ "d" ];
          source "b" ~typ:"" ~path:"in/{DIGITS(d)}.log" [ "d" ];
        ]
      ~datasets:[] ~files:[] ~texts:[]
      "two_sources_with_one_dimension_name_collide_whatever_their_shapes"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source a: FILE(ext: \".log\", dims: [d])\n\
      \    path: \"in/{DATE(d)}\"\n\
       source b: FILE(ext: \".log\", dims: [d])\n\
      \    path: \"in/{DIGITS(d)}\"\n"
      [
        ( Check,
          [ problems [ Problem.Same_path { first = "a"; second = "b"; path = "in/{d}.log" } ] ] );
      ];
    test
      ~sources:
        [
          source "a" ~typ:"" ~path:"in/{DATE(d)}.log" [ "d" ];
          source "b" ~typ:"" ~path:"in/{DIGITS(n)}.log" [ "n" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "two_sources_with_different_dimension_names_do_not_collide"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source a: FILE(ext: \".log\", dims: [d])\n\
      \    path: \"in/{DATE(d)}\"\n\
       source b: FILE(ext: \".log\", dims: [n])\n\
      \    path: \"in/{DIGITS(n)}\"\n"
      [ (Check, []) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_dropped_group_can_leave_two_open_shapes_touching"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    default: \"in/{DIGITS(a)}[-{c}_]{DIGITS(b)}\"\n",
          [ problems [ Problem.Touching_shapes { product = "s"; dropped = true } ] ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DIGITS(a)}[-{c}_]{DIGITS(b)}.txt" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_dropped_group_in_a_source_rule_can_leave_two_open_shapes_touching"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n\
      \    path: \"in/{DIGITS(a)}[-{c}_]{DIGITS(b)}\"\n"
      [ (Check, [ problems [ Problem.Touching_shapes { product = "s"; dropped = true } ] ]) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DIGITS(a)}-[{c}-]{DIGITS(b)}.txt" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_dropped_group_leaving_a_separator_is_fine"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n\
      \    path: \"in/{DIGITS(a)}-[{c}-]{DIGITS(b)}\"\n"
      [ (Check, []) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DIGITS(a)}{b}.txt" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_value_of_any_length_beside_another_is_an_error_in_in/{DIGITS(a)}{b}.txt"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n\
      \    path: \"in/{DIGITS(a)}{b}\"\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Touching_values
                  { product = "s"; dropped = false; first = "a"; second = "b" };
              ];
          ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{a}{b}.txt" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_value_of_any_length_beside_another_is_an_error_in_in/{a}{b}.txt"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n\
      \    path: \"in/{a}{b}\"\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Touching_values
                  { product = "s"; dropped = false; first = "a"; second = "b" };
              ];
          ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{a}{DIGITS(b)}.txt" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[]
      "a_value_of_any_length_beside_another_is_an_error_in_in/{a}{DIGITS(b)}.txt"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n\
      \    path: \"in/{a}{DIGITS(b)}\"\n"
      [
        ( Check,
          [
            problems
              [
                Problem.Touching_values
                  { product = "s"; dropped = false; first = "a"; second = "b" };
              ];
          ] );
      ];
    test
      ~sources:
        [
          source "s" ~typ:"" ~path:"in/{YEAR(y)}{b}.txt" [ "y"; "b" ];
          source "t" ~typ:"" ~path:"in/{b}{YEAR(y)}.txt" [ "y"; "b" ];
        ]
      ~datasets:[]
      ~files:[ "in/2024x.txt"; "in/x2024.txt" ]
      ~texts:[] "a_fixed_length_shape_beside_an_unshaped_placeholder_splits_where_it_ends"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation read_t: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [y, b])\n\
      \    path: \"in/{YEAR(y)}{b}\"\n\
       source t: FILE(ext: \".txt\", dims: [y, b])\n\
      \    path: \"in/{b}{YEAR(y)}\"\n\
       product read_s: read_s(s)\n\
       product read_t: read_t(t)\n"
      [
        ( Plan "data",
          [
            has "external_inputs.*.entities" "{\"y\":\"2024\",\"b\":\"x\"}";
            at "external_inputs.*.product" "[\"s\",\"t\"]";
          ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{a}-{b}.txt" [ "a"; "b" ] ]
      ~datasets:[] ~files:[] ~texts:[] "an_output_may_put_placeholders_side_by_side"
      "operation f: (s: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        f {s} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [a, b])\n\
      \    path: \"in/{a}-{b}\"\n\
       product o: f(s)\n\
      \    path: \"out/{a}{b}\"\n"
      [ (Check, []) ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"in/{DATE(d)}.log" [ "d" ] ]
      ~datasets:[]
      ~files:
        [
          "in/1900-02-29.log";
          "in/2000-02-29.log";
          "in/2024-02-29.log";
          "in/2100-02-29.log";
          "in/1899-01-01.log";
          "in/2100-01-01.log";
          "in/2023-02-29.log";
        ]
      ~texts:[] "a_date_on_a_leap_day_follows_the_century_rule"
      "operation read_s: (x: FILE(ext: \".log\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".log\", dims: [d])\n\
      \    path: \"in/{DATE(d)}\"\n\
       product read_s: read_s(s)\n"
      [ (Plan "data", [ at "external_inputs.*.entities.d" "[\"2000-02-29\",\"2024-02-29\"]" ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "runs/2024/a.txt"; "runs/2025/a.txt"; "runs/abc/a.txt"; "runs/2124/a.txt" ]
      ~texts:[] "a_folder_source_takes_a_shape"
      "operation read_s: (x: FOLDER()) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FOLDER(T, dims: [y])\n\
      \    path: \"runs/{YEAR(y)}\"\n\
       product read_s: read_s(s)\n"
      [ (Plan "data", [ at "external_inputs.*.path" "[\"runs/2024\",\"runs/2025\"]" ]) ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "site-a/2024-01-05.raw"; "site-a/2024-01-05.json"; "site-a/notes.raw"; "site-a/notes.json";
        ]
      ~texts:[] "a_companion_inherits_the_shape"
      "operation read_raw: (x: FILE(ext: \".raw\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation read_meta: (x: FILE(ext: \".json\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source raw: FILE(ext: \".raw\", dims: [site, d])\n\
      \    path: \"site-{site}/{DATE(d)}\"\n\
       source meta: FILE(ext: \".json\")\n\
      \    path: \"{DIR(raw)}/{STEM(raw)}\"\n\
       product read_raw: read_raw(raw)\n\
       product read_meta: read_meta(meta)\n"
      [ (Plan "data", [ at "external_inputs.#" "2" ]) ];
    test
      ~sources:
        [
          source "s" ~typ:"" ~path:"in/{DATE(d)}.txt" [ "d" ];
          source "t" ~typ:"" ~path:"in/{DATE(d)}[-{DIGITS(v)}].txt" [ "d"; "v" ];
        ]
      ~datasets:[]
      ~files:
        [
          "in/2024-01-05.txt"; "in/2024-01-05-2.txt"; "in/2024-01-06-xx.txt"; "in/2024-01-07-3.txt";
        ]
      ~texts:[] "a_shape_inside_an_optional_group_applies_where_the_group_is_kept"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation read_t: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [d])\n\
      \    path: \"in/{DATE(d)}\"\n\
       source t: FILE(ext: \".txt\", dims: [d, v])\n\
      \    path: \"in/{DATE(d)}[-{DIGITS(v)}]\"\n\
       product read_s: read_s(s)\n\
       product read_t: read_t(t)\n"
      [
        ( Plan "data",
          [
            has "external_inputs.*.entities" "{\"d\":\"2024-01-05\"}";
            has "external_inputs.*.entities" "{\"d\":\"2024-01-05\",\"v\":\"2\"}";
            has "external_inputs.*.entities" "{\"d\":\"2024-01-07\",\"v\":\"3\"}";
            at "external_inputs.#" "3";
          ] );
      ];
    test
      ~sources:[ source "s" ~typ:"" ~path:"" [ "d" ] ]
      ~datasets:[]
      ~files:[ "in/2024-01-05.txt"; "in/2024-01-06.txt"; "in/notes.txt" ]
      ~texts:[] "a_recipes_shared_default_takes_a_shape"
      "operation read_s: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"{PRODUCT()}[/{ENTITIES()}]\"\n\
       default ext: \".txt\"\n\
       source s: FILE(ext: \".txt\", dims: [d])\n\
       product read_s: read_s(s)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\nroot: \"data\"\ninputs:\n    default: \"in/{DATE(d)}\"\n",
          [ jobs 2 ] );
      ];
  ]
