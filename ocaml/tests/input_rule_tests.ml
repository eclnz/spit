open Plan_support

let tests =
  [
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "prefer_keeps_one_path_of_an_identity_and_records_the_rest"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            at "jobs.*.outputs.output.entities.site" "[\"alder\",\"dune\",\"sedge\"]";
            at "jobs.1.inputs.offset.0.path" "\"coast/dune/calibration.txt\"";
            at "removed.0.product" "\"calibration\"";
            at "removed.0.entities" "{\"region\":\"coast\",\"site\":\"dune\"}";
            at "removed.0.rule" "\"prefer: \\\"*/*/calibration.txt\\\"\"";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "two_paths_of_one_identity_without_a_preference_are_an_error"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n",
          [ problems [ Problem.Inventory_duplicate "calibration" ] ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "an_exclusion_removes_one_artifact_and_says_why"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: reading[where: {region: \"valley\", site: \"sedge\", day: \"3\"}]\n\
            \    reason: \"a broken sensor\"\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            at "removed.0.rule"
              "\"exclude: reading[where: {region: \\\"valley\\\", site: \\\"sedge\\\", day: \
               \\\"3\\\"}]\"";
            at "removed.0.reason" "\"a broken sensor\"";
            at "removed.0.origin" "\"line 7\"";
            at "jobs.2.inputs.days.*.entities.day" "[\"1\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "an_exclusion_naming_some_dimensions_removes_every_artifact_with_those_values"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: reading[where: {site: \"sedge\", day: \"3\"}]\n\
             exclude: reading[where: {region: \"coast\", day: \"1\"}]\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            at "removed.0.entities" "{\"day\":\"3\",\"region\":\"valley\",\"site\":\"sedge\"}";
            at "removed.1.entities.site" "\"alder\"";
            at "removed.2.entities.site" "\"dune\"";
            at "removed.2.rule"
              "\"exclude: reading[where: {region: \\\"coast\\\", day: \\\"1\\\"}]\"";
            at "jobs.0.inputs.days.*.entities.day" "[\"2\"]";
            at "jobs.1.inputs.days.*.entities.day" "[\"2\"]";
            at "jobs.2.inputs.days.*.entities.day" "[\"1\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "an_exclusion_that_matches_nothing_is_an_error"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: reading[where: {region: \"valley\", site: \"sedge\", day: \"9\"}]\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            problems
              [
                Problem.Exclusion_matches_nothing
                  "exclude: reading[where: {region: \"valley\", site: \"sedge\", day: \"9\"}]";
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "an_exclusion_removes_a_group_from_every_source"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: GROUP({region: \"valley\"})\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            at "jobs.*.outputs.output.entities.site" "[\"alder\",\"dune\"]";
            at "removed.0.product" "null";
            at "removed.0.entities" "{\"region\":\"valley\"}";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "a_conditional_exclusion_counts_a_folder_with_no_files"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: GROUPS([region, site], when: COUNT(reading) < 2)\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            at "jobs.*.outputs.output.entities.site" "[\"alder\",\"dune\",\"sedge\"]";
            at "removed.1.entities" "{\"region\":\"valley\",\"site\":\"reed\"}";
            at "removed.1.found" "0";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "a_count_of_a_selection_judges_a_group_by_its_values"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: GROUPS([region, site], when: COUNT(reading[where: {day: \"3\"}]) > 0)\n\
             exclude: GROUPS([region, site], when: COUNT(reading[where: {day: \"1\"}]) == 0)\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            at "jobs.*.outputs.output.entities.site" "[\"alder\",\"dune\"]";
            at "removed.*.entities.site" "[\"dune\",\"sedge\",\"reed\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "a_group_two_rules_remove_is_recorded_once"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: GROUPS([region, site], when: COUNT(reading[where: {day: \"3\"}]) > 0)\n\
             exclude: GROUPS([region, site], when: COUNT(reading[where: {day: \"2\"}]) == 0)\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            at "jobs.*.outputs.output.entities.site" "[\"alder\",\"dune\"]";
            at "removed.*.entities.site" "[\"dune\",\"sedge\",\"reed\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "a_requirement_that_holds_lets_the_plan_through"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             exclude: GROUP({region: \"valley\"})\n\
             require: GROUPS([region], when: COUNT(CONTEXTS([region, site])) >= 2)\n\
             prefer: \"*/*/calibration.txt\"\n",
          [ at "jobs.*.outputs.output.entities.site" "[\"alder\",\"dune\"]" ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "coast/alder/1.csv";
          "coast/alder/2.csv";
          "coast/alder/calibration.txt";
          "coast/dune/1.csv";
          "coast/dune/2.csv";
          "coast/dune/calibration.txt";
          "coast/dune/calibration_2024.txt";
          "valley/reed/calibration.txt";
          "valley/sedge/1.csv";
          "valley/sedge/3.csv";
          "valley/sedge/calibration.txt";
        ]
      ~texts:[] "a_requirement_that_fails_names_its_group"
      "operation clean: (days: MANY(FILE(Readings, ext: \".csv\")), offset: FILE(Offset, ext: \
       \".txt\")) -> FILE(Readings, ext: \"\")\n\
      \    command:\n\
      \        clean {days} {offset} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source reading: FILE(Readings, ext: \".csv\", dims: [region, site, day])\n\
       source calibration: FILE(Offset, ext: \".txt\", dims: [region, site])\n\
       product cleaned: clean(reading[vary: [day]], calibration)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             root: \"data\"\n\
             inputs:\n\
            \    reading: \"{region}/{site}/{day}\"\n\
            \    calibration: \"{region}/{site}/calibration*\"\n\
            \    contexts: \"{region}/{site}\"\n\
             require: GROUPS([region, site], when: COUNT(reading) == 2)\n\
             prefer: \"*/*/calibration.txt\"\n",
          [
            problems
              [
                Problem.Requirement_failed
                  {
                    rule = "require: GROUPS([region, site], when: COUNT(reading) == 2)";
                    group = "region=valley,site=reed";
                    found = "0";
                  };
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[ "in/a.csv"; "lists/a.txt" ] ~texts:[]
      "a_recipe_default_covers_sources_with_no_rule_of_their_own"
      "operation join: (table: FILE(Table, ext: \".csv\"), list: FILE(List, ext: \".txt\")) -> \
       FILE(Table, ext: \"\")\n\
      \    command:\n\
      \        join {table} {list} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source table: FILE(Table, ext: \".csv\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       source list: FILE(List, ext: \".txt\", dims: [id])\n\
       product joined: join(table, list)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\nroot: \"data\"\ninputs:\n    default: \"lists/{id}\"\n",
          [ at "jobs.0.inputs.list.0.path" "\"lists/a.txt\"" ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[ "in/a_2024.csv" ] ~texts:[]
      "a_star_matches_within_one_name_and_the_plan_reads_the_file_it_found"
      "operation read_table: (x: FILE(ext: \".csv\")) -> FILE(ext: \"\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source table: FILE(Table, ext: \".csv\", dims: [id])\n\
      \    path: \"in/{id}_*\"\n\
       product read_table: read_table(table)\n"
      [
        ( Plan "data",
          [
            at "external_inputs.0.path" "\"in/a_2024.csv\"";
            at "external_inputs.0.entities" "{\"id\":\"a\"}";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[ "in/a.txt" ] ~texts:[]
      "an_output_screen_runs_after_its_job_and_judges_every_reader"
      "screen positive:\n\
      \    command:\n\
      \        grep -Eq '^[1-9]' {ARTIFACT()}\n\
       operation copy: (x: FILE(Count, ext: \".txt\")) -> FILE(Count, ext: \"\", screen: [positive])\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source count: FILE(Count, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product copied: copy(count)\n"
      [
        ( Plan "data",
          [
            at "jobs.0.screens.0.when" "\"after\"";
            at "jobs.0.screens.0.screen" "\"positive\"";
            at "jobs.0.screens.0.product_scope" "true";
            at "jobs.0.screens.0.command.3" "[{\"path\":\"out/copied/site=a\"}]";
            at "screen_records" "{\"copied\":\"out/copied.screens.csv\"}";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[ "in/a.txt" ] ~texts:[]
      "an_input_port_screen_judges_one_job_input"
      "screen positive:\n\
      \    command:\n\
      \        grep -Eq '^[1-9]' {ARTIFACT()}\n\
       operation copy: (x: FILE(Count, ext: \".txt\", screen: [positive])) -> FILE(Count, ext: \"\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source count: FILE(Count, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product copied: copy(count)\n"
      [
        ( Plan "data",
          [
            at "jobs.0.screens.0.when" "\"before\"";
            at "jobs.0.screens.0.product_scope" "false";
            at "screen_records" "{\"count\":\"count.screens.csv\"}";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_unknown_screen_is_an_error"
      "screen positive:\n\
      \    command:\n\
      \        grep -Eq '^[1-9]' {ARTIFACT()}\n\
       operation copy: (x: FILE(Count, ext: \".txt\")) -> FILE(Count, ext: \"\", screen: [negative])\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source count: FILE(Count, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product copied: copy(count)\n"
      [ (Check, [ problems [ Problem.Screen_unknown "negative" ] ]) ];
  ]
