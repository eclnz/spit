open Plan_support

let tests =
  [
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_flag_on_a_source_targets_each_artifact_and_names_its_file_from_the_recipe"
      "flag: motion\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\")\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot], flag: [motion])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n"
      [
        ( Recipe "pipeline: \"pipeline.spit\"\nroot: \"data\"\nflag motion: \"qc/motion.csv\"\n",
          [
            at "reviews.*.name" "[\"motion\"]";
            at "reviews.0.kind" "\"flag\"";
            ends "reviews.0.file" "/qc/motion.csv";
            at "reviews.0.targets.*.artifact.path" "[\"input/allotment.txt\",\"input/garden.txt\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_recipe_names_a_flags_file_with_flag_not_review"
      "flag: motion\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\")\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot], flag: [motion])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n"
      [
        ( Recipe "pipeline: \"pipeline.spit\"\nroot: \"data\"\nreview motion: \"qc/motion.csv\"\n",
          [ problems [ Problem.Recipe_review_unknown "motion" ] ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_recipe_names_a_reviews_file_with_review_not_flag"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\nroot: \"data\"\nflag looked_at: \"qc/looked_at.csv\"\n",
          [ problems [ Problem.Recipe_flag_unknown "looked_at" ] ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_undeclared_flag_is_an_error"
      "source list: FILE(Lines, ext: \".txt\", dims: [plot], flag: [motion])\n\
      \    path: \"input/{plot}\"\n"
      [ (Check, [ problems [ Problem.Flag_unknown "motion" ] ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_review_on_an_output_targets_each_artifact_it_makes"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation count: (list: FILE(Lines, ext: \"\")) -> FILE(Count, ext: \"\")\n\
      \    command:\n\
      \        wc -l < {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product counted: count(tidied)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\nroot: \"data\"\nreview looked_at: \"qc/looked_at.csv\"\n",
          [
            jobs 4;
            at "reviews.*.name" "[\"looked_at\"]";
            at "reviews.0.kind" "\"review\"";
            at "reviews.0.dimensions" "[\"plot\"]";
            at "reviews.0.targets.*.artifact.path"
              "[\"out/tidied/plot=allotment\",\"out/tidied/plot=garden\"]";
            at "reviews.0.targets.*.input" "[null,null]";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_review_names_its_file_from_the_recipe"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation count: (list: FILE(Lines, ext: \"\")) -> FILE(Count, ext: \"\")\n\
      \    command:\n\
      \        wc -l < {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product counted: count(tidied)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\nroot: \"data\"\nreview looked_at: \"qc/looked_at.csv\"\n",
          [ ends "reviews.0.file" "/qc/looked_at.csv" ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_review_without_a_recipe_has_no_file"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation count: (list: FILE(Lines, ext: \"\")) -> FILE(Count, ext: \"\")\n\
      \    command:\n\
      \        wc -l < {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product counted: count(tidied)\n"
      [ (Plan "data", [ at "reviews.0.file" "null"; at "reviews.0.targets.#" "2" ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_default_review_judges_every_output_unless_one_opts_out"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\")\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation total: (lists: MANY(FILE(Lines, ext: \"\"))) -> FILE(Lines, ext: \"\", review: \
       [!looked_at])\n\
      \    command:\n\
      \        cat {lists} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       default review: [looked_at]\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product everything: total(tidied[vary: [plot]])\n"
      [ (Plan "data", [ at "reviews.0.targets.*.artifact.product" "[\"tidied\",\"tidied\"]" ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_review_on_an_input_port_targets_each_job_reading_it"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\", review: [looked_at])) -> FILE(Lines, ext: \
       \"\")\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n"
      [
        ( Plan "data",
          [
            at "reviews.0.targets.*.artifact.path" "[\"input/allotment.txt\",\"input/garden.txt\"]";
            at "reviews.0.targets.*.input" "[{\"job\":1,\"port\":0},{\"job\":2,\"port\":0}]";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[ "input/allotment.txt" ] ~texts:[]
      "a_review_judges_only_the_dimensions_its_products_share"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation total: (lists: MANY(FILE(Lines, ext: \"\"))) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        cat {lists} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product everything: total(tidied[vary: [plot]])\n"
      [ (Plan "data", [ at "reviews.0.dimensions" "[]"; at "reviews.0.targets.#" "2" ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "an_unknown_review_is_an_error"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation count: (list: FILE(Lines, ext: \"\")) -> FILE(Count, ext: \"\")\n\
      \    command:\n\
      \        wc -l < {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product counted: count(tidied)\n"
      [ (Check, [ problems [ Problem.Review_unknown "looked" ] ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_recipe_names_only_reviews_the_pipeline_declares"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation count: (list: FILE(Lines, ext: \"\")) -> FILE(Count, ext: \"\")\n\
      \    command:\n\
      \        wc -l < {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product counted: count(tidied)\n"
      [
        ( Recipe "pipeline: \"pipeline.spit\"\nroot: \"data\"\nreview other: \"qc/other.csv\"\n",
          [ problems [ Problem.Recipe_review_unknown "other" ] ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/allotment.txt"; "input/garden.txt" ]
      ~texts:[] "a_recipe_gives_a_review_one_file"
      "review: looked_at\n\
       operation tidy: (list: FILE(Lines, ext: \".txt\")) -> FILE(Lines, ext: \"\", review: \
       [looked_at])\n\
      \    command:\n\
      \        sort -u {list} > {output}\n\
       operation count: (list: FILE(Lines, ext: \"\")) -> FILE(Count, ext: \"\")\n\
      \    command:\n\
      \        wc -l < {list} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"out/{PRODUCT()}[/{ENTITIES()}]\"\n\
       source list: FILE(Lines, ext: \".txt\", dims: [plot])\n\
      \    path: \"input/{plot}\"\n\
       product tidied: tidy(list)\n\
       product counted: count(tidied)\n"
      [
        ( Recipe
            "pipeline: \"pipeline.spit\"\n\
             review looked_at: \"one.csv\"\n\
             review looked_at: \"two.csv\"\n",
          [ fails [ "supplied twice"; "review looked_at" ] ] );
      ];
  ]
