open Plan_support

let tests =
  [
    test ~sources:[] ~datasets:[]
      ~files:
        [
          "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.nii.gz";
          "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.bvec";
          "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.bval";
          "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.json";
          "sub-01/ses-1/fmap/sub-01_ses-1_epi.nii.gz";
        ]
      ~texts:[] "each_sidecar_takes_its_path_from_the_source_it_sits_beside"
      "operation fit: (dwi: FILE(Dwi, ext: \".nii.gz\"), bvec: FILE(Bvec, ext: \".bvec\"), bval: \
       FILE(Bval, ext: \".bval\"), json: FILE(Metadata, ext: \".json\"), b0: FILE(B0, ext: \
       \".nii.gz\")) -> FILE(Model, ext: \"\")\n\
      \    command:\n\
      \        fit {dwi} {bvec} {bval} {json} {b0} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source raw_dwi: FILE(Dwi, ext: \".nii.gz\", dims: [sub, ses, run])\n\
      \    path: \"sub-{sub}/ses-{ses}/dwi/sub-{sub}_ses-{ses}_run-{run}_dwi\"\n\
       source reverse_b0: FILE(B0, ext: \".nii.gz\", dims: [sub, ses])\n\
      \    path: \"sub-{sub}/ses-{ses}/fmap/sub-{sub}_ses-{ses}_epi\"\n\
       product model: fit(raw_dwi, dwi_bvec, dwi_bval, dwi_json, reverse_b0)\n\
       source dwi_bvec: FILE(Bvec, ext: \".bvec\")\n\
      \    path: \"{DIR(raw_dwi)}/{STEM(raw_dwi)}\"\n\
       source dwi_bval: FILE(Bval, ext: \".bval\")\n\
      \    path: \"{DIR(raw_dwi)}/{STEM(raw_dwi)}\"\n\
       source dwi_json: FILE(Metadata, ext: \".json\")\n\
      \    path: \"{DIR(raw_dwi)}/{STEM(raw_dwi)}\"\n"
      [
        ( Plan "data",
          [
            jobs 1;
            at "jobs.0.inputs.bvec.0.path" "\"sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.bvec\"";
            at "jobs.0.inputs.bval.0.path" "\"sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.bval\"";
            at "jobs.0.inputs.json.0.path" "\"sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.json\"";
            at "jobs.0.inputs.json.0.entities" "{\"sub\":\"01\",\"ses\":\"1\",\"run\":\"1\"}";
            at "jobs.0.inputs.b0.0.path" "\"sub-01/ses-1/fmap/sub-01_ses-1_epi.nii.gz\"";
          ] );
      ];
    test ~sources:[]
      ~datasets:[ ("data", []) ]
      ~files:
        [
          "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.nii.gz";
          "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.bvec";
          "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.bval";
          "sub-01/ses-1/fmap/sub-01_ses-1_epi.nii.gz";
        ]
      ~texts:[] "a_missing_sidecar_names_its_path"
      "operation fit: (dwi: FILE(Dwi, ext: \".nii.gz\"), bvec: FILE(Bvec, ext: \".bvec\"), bval: \
       FILE(Bval, ext: \".bval\"), json: FILE(Metadata, ext: \".json\"), b0: FILE(B0, ext: \
       \".nii.gz\")) -> FILE(Model, ext: \"\")\n\
      \    command:\n\
      \        fit {dwi} {bvec} {bval} {json} {b0} {output}\n\
       default path: \"out/{PRODUCT()}/{ENTITIES()}\"\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source raw_dwi: FILE(Dwi, ext: \".nii.gz\", dims: [sub, ses, run])\n\
      \    path: \"sub-{sub}/ses-{ses}/dwi/sub-{sub}_ses-{ses}_run-{run}_dwi\"\n\
       source reverse_b0: FILE(B0, ext: \".nii.gz\", dims: [sub, ses])\n\
      \    path: \"sub-{sub}/ses-{ses}/fmap/sub-{sub}_ses-{ses}_epi\"\n\
       product model: fit(raw_dwi, dwi_bvec, dwi_bval, dwi_json, reverse_b0)\n\
       source dwi_bvec: FILE(Bvec, ext: \".bvec\")\n\
      \    path: \"{DIR(raw_dwi)}/{STEM(raw_dwi)}\"\n\
       source dwi_bval: FILE(Bval, ext: \".bval\")\n\
      \    path: \"{DIR(raw_dwi)}/{STEM(raw_dwi)}\"\n\
       source dwi_json: FILE(Metadata, ext: \".json\")\n\
      \    path: \"{DIR(raw_dwi)}/{STEM(raw_dwi)}\"\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.Companion_missing
                  { product = "dwi_json"; path = "sub-01/ses-1/dwi/sub-01_ses-1_run-1_dwi.json" };
              ];
          ] );
      ];
    test
      ~sources:
        [ source "location" ~typ:"Site" ~path:"{region}/{site}/site.json" [ "region"; "site" ] ]
      ~datasets:[]
      ~files:[ "coast/dune/site.json"; "coast/dune/site.txt" ]
      ~texts:[] "a_source_can_take_its_path_from_another_source"
      "operation card: (location: FILE(Site, ext: \".json\"), note: FILE(Text, ext: \".txt\")) -> \
       FILE(Text, ext: \".txt\")\n\
      \    command:\n\
      \        cat {note} {location} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source location: FILE(Site, ext: \".json\", dims: [region, site])\n\
      \    path: \"{region}/{site}/site\"\n\
       source location_note: FILE(Text, ext: \".txt\")\n\
      \    path: \"{DIR(location)}/{STEM(location)}\"\n\
       product cards: card(location, location_note)\n\
      \    path: \"cards/{region}/{site}\"\n"
      [
        ( Plan "data",
          [
            at "jobs.0.inputs.note.0.path" "\"coast/dune/site.txt\"";
            at "jobs.0.inputs.note.0.entities" "{\"region\":\"coast\",\"site\":\"dune\"}";
          ] );
      ];
    test
      ~sources:[ source "board" ~typ:"Table" ~path:"in/{site}.tsv" [ "site" ] ]
      ~datasets:[] ~files:[ "in/dune.tsv" ] ~texts:[]
      "an_output_can_take_its_path_from_another_output"
      "operation write: (board: FILE(Table, ext: \".tsv\")) -> (report: FILE(Text, ext: \".txt\"), \
       summary: FILE(Text, ext: \".txt\"))\n\
      \    command:\n\
      \        report {board} {report} {summary}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source board: FILE(Table, ext: \".tsv\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product written, written_summary: write(board)\n\
      \    outputs:\n\
      \        written:\n\
      \            path: \"report/{site}\"\n\
      \        written_summary:\n\
      \            path: \"{DIR(written)}/{STEM(written)}_summary\"\n"
      [
        ( Plan "data",
          [
            at "jobs.0.outputs.report.path" "\"report/dune.txt\"";
            at "jobs.0.outputs.summary.path" "\"report/dune_summary.txt\"";
          ] );
      ];
    test
      ~sources:[ source "series" ~typ:"Readings" ~path:"in/{site}.csv" [ "site" ] ]
      ~datasets:[] ~files:[ "in/dune.csv" ] ~texts:[] "an_output_can_sit_beside_its_input"
      "operation index: (series: FILE(Readings, ext: \".csv\")) -> FILE(Index, ext: \".idx\")\n\
      \    command:\n\
      \        sh -c 'wc -l < \"$1\" > \"$1.idx\"' sh {series}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source series: FILE(Readings, ext: \".csv\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product indexed: index(series)\n\
      \    path: \"{DIR(series)}/{STEM(series)}\"\n"
      [ (Plan "data", [ at "jobs.0.outputs.output.path" "\"in/dune.idx\"" ]) ];
    test
      ~sources:
        [
          source "a" ~typ:"" ~path:"in/{id}.txt" [ "id" ];
          source "b" ~typ:"" ~path:"{a$name}.txt" [ "id" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "a_path_reads_only_dir_or_stem_of_another_artifact"
      "source a: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"{id}\"\n\
       source b: FILE(ext: \".txt\")\n\
      \    path: \"{NAME(a)}\"\n"
      [ (Check, [ parses [ Ast.Invalid_pattern "`NAME` is not a path placeholder" ] ]) ];
    test
      ~sources:[ source "b" ~typ:"" ~path:"{DIR(missing)}/b.txt" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_reference_names_a_product"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source b: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"{DIR(missing)}/b\"\n"
      [
        (Check, [ problems [ Problem.Reference_unknown { product = "b"; reference = "missing" } ] ]);
      ];
    test
      ~sources:[ source "b" ~typ:"" ~path:"{DIR(b)}/{id}.txt" [ "id" ] ]
      ~datasets:[] ~files:[] ~texts:[] "a_rule_cannot_refer_to_its_own_product"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source b: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"{DIR(b)}/{id}\"\n"
      [ (Check, [ problems [ Problem.Reference_self "b" ] ]) ];
    test
      ~sources:
        [
          source "raw" ~typ:"" ~path:"in/{id}.txt" [ "id" ];
          source "late" ~typ:"" ~path:"{DIR(copied)}/late.txt" [ "id" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "a_source_cannot_take_its_path_from_an_output"
      "operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source raw: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       source late: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"{DIR(copied)}/late\"\n\
       product copied: copy(raw)\n\
      \    path: \"out/{id}\"\n"
      [
        ( Check,
          [ problems [ Problem.Reference_not_source { product = "late"; reference = "copied" } ] ]
        );
      ];
    test
      ~sources:
        [
          source "a" ~typ:"" ~path:"in/{id}.txt" [ "id" ];
          source "b" ~typ:"" ~path:"{DIR(a)}/{STEM(a)}_{run}.txt" [ "id"; "run" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "a_reference_has_the_same_dimensions"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source a: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       source b: FILE(ext: \".txt\", dims: [id, run])\n\
      \    path: \"{DIR(a)}/{STEM(a)}_{run}\"\n"
      [ (Check, [ problems [ Problem.Reference_dimensions { product = "b"; reference = "a" } ] ]) ];
    test
      ~sources:
        [
          source "a" ~typ:"" ~path:"in/{id}.txt" [ "id" ];
          source "b" ~typ:"" ~path:"{DIR(a)}/{STEM(a)}.b" [ "id" ];
          source "c" ~typ:"" ~path:"{DIR(b)}/{STEM(b)}.c" [ "id" ];
        ]
      ~datasets:[] ~files:[] ~texts:[] "a_reference_is_not_a_chain"
      "default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       source a: FILE(ext: \".txt\", dims: [id])\n\
      \    path: \"in/{id}\"\n\
       source b: FILE(ext: \".b\", dims: [id])\n\
      \    path: \"{DIR(a)}/{STEM(a)}\"\n\
       source c: FILE(ext: \".c\", dims: [id])\n\
      \    path: \"{DIR(b)}/{STEM(b)}\"\n"
      [
        ( Check,
          [ problems [ Problem.Reference_chain { product = "c"; reference = "b"; next = "a" } ] ] );
      ];
  ]
