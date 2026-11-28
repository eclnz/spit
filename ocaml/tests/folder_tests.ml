open Plan_support

let tests =
  [
    test ~sources:[] ~datasets:[]
      ~files:[ "input/alpha/day1/morning.txt"; "input/alpha/evening.txt"; "input/beta/noon.txt" ]
      ~texts:[] "a_folder_source_is_found_and_given_to_a_command_by_its_path"
      "operation copy: (notes: FOLDER(Notes)) -> FOLDER(Album)\n\
      \    command:\n\
      \        cp -R {notes}/. {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"output/{PRODUCT()}/{ENTITIES()}\"\n\
       source trip: FOLDER(Notes, dims: [trip])\n\
      \    path: \"input/{trip}\"\n\
       product album: copy(trip)\n"
      [
        ( Plan "data",
          [
            jobs 2;
            at "jobs.*.inputs.notes.0.path" "[\"input/alpha\",\"input/beta\"]";
            at "jobs.*.inputs.notes.0.kind" "[\"folder\",\"folder\"]";
            at "jobs.0.outputs.output.path" "\"output/album/trip=alpha\"";
            at "jobs.0.outputs.output.kind" "\"folder\"";
            at "jobs.0.commands.0.command.2" "[{\"path\":\"input/alpha\"},\"/.\"]";
          ] );
      ];
    test ~sources:[]
      ~datasets:[ ("data", []) ]
      ~files:[] ~texts:[] "a_missing_source_folder_is_an_error"
      "operation copy: (notes: FOLDER(Notes)) -> FOLDER(Album)\n\
      \    command:\n\
      \        cp -R {notes}/. {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"output/{PRODUCT()}/{ENTITIES()}\"\n\
       source trip: FOLDER(Notes, dims: [trip])\n\
      \    path: \"input/{trip}\"\n\
       product album: copy(trip)\n"
      [ (Plan "data", [ problems [ Problem.No_files "trip" ] ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/alpha/day1/morning.txt"; "input/alpha/evening.txt"; "input/beta/noon.txt" ]
      ~texts:[] "a_folder_takes_no_default_extension"
      "operation copy: (notes: FOLDER(Notes)) -> FOLDER(Album)\n\
      \    command:\n\
      \        cp -R {notes}/. {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"output/{PRODUCT()}/{ENTITIES()}\"\n\
       default ext: \".txt\"\n\
       source trip: FOLDER(Notes, dims: [trip])\n\
      \    path: \"input/{trip}\"\n\
       product album: copy(trip)\n"
      [ (Plan "data", [ at "jobs.0.outputs.output.path" "\"output/album/trip=alpha\"" ]) ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/alpha/day1/morning.txt"; "input/alpha/evening.txt"; "input/beta/noon.txt" ]
      ~texts:[] "a_source_may_sit_in_a_source_folder"
      "operation copy: (notes: FOLDER(Notes)) -> FOLDER(Album)\n\
      \    command:\n\
      \        cp -R {notes}/. {output}\n\
       operation read: (note: FILE(Text, ext: \".txt\")) -> FILE(Text, ext: \"\")\n\
      \    command:\n\
      \        cat {note} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"output/{PRODUCT()}/{ENTITIES()}\"\n\
       source trip: FOLDER(Notes, dims: [trip])\n\
      \    path: \"input/{trip}\"\n\
       source note: FILE(Text, ext: \".txt\", dims: [trip])\n\
      \    path: \"input/{trip}/evening\"\n\
       product album: copy(trip)\n\
       product read_note: read(note)\n"
      [
        ( Plan "data",
          [
            at "external_inputs.*.path"
              "[\"input/alpha\",\"input/alpha/evening.txt\",\"input/beta\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[]
      ~files:[ "input/alpha/day1/morning.txt"; "input/alpha/evening.txt"; "input/beta/noon.txt" ]
      ~texts:[] "nothing_is_written_in_a_folder_a_job_writes"
      "operation copy: (notes: FOLDER(Notes)) -> FOLDER(Album)\n\
      \    command:\n\
      \        cp -R {notes}/. {output}\n\
       operation count: (album: FOLDER(Album)) -> FILE(Count, ext: \".txt\")\n\
      \    command:\n\
      \        ls {album} > {output}\n\
       default entities: ENTITY_FORMAT(assignment: \"=\", separator: \"_\")\n\
       default path: \"output/{PRODUCT()}/{ENTITIES()}\"\n\
       source trip: FOLDER(Notes, dims: [trip])\n\
      \    path: \"input/{trip}\"\n\
       product album: copy(trip)\n\
       product counted: count(album)\n\
      \    path: \"output/album/{ENTITIES()}/count\"\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.Inside_output_folder
                  {
                    product = "counted";
                    folder = "album";
                    path = "output/album/trip=alpha/count.txt";
                  };
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[ "in/dune.txt"; "in/kelp.txt" ] ~texts:[]
      "a_seeded_folder_names_its_input_port_in_the_dag"
      "operation bundle: (means: MANY(FILE(Mean, ext: \".txt\"))) -> FOLDER(Bundle)\n\
      \    command:\n\
      \        cp {means} {output}/\n\
       operation catalogue: (bundle: FOLDER(Bundle)) -> FOLDER(Catalogue, seed: bundle)\n\
      \    command:\n\
      \        sh -c 'ls \"$1\" > \"$1/index.txt\"' sh {output}\n\
       source mean: FILE(Mean, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product bundled: bundle(mean[vary: [site]])\n\
      \    path: \"out/bundled\"\n\
       product catalogued: catalogue(bundled)\n\
      \    path: \"out/catalogued\"\n"
      [
        ( Plan "data",
          [
            at "jobs.1.seed_folders" "{\"output\":\"bundle\"}";
            at "jobs.1.outputs.output.kind" "\"folder\"";
            at "jobs.0.commands.0.command.3" "[{\"path\":\"out/bundled\"},\"/\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "a_seed_names_one_folder_input"
      "operation bundle: (means: MANY(FILE(Mean, ext: \".txt\"))) -> FOLDER(Bundle)\n\
      \    command:\n\
      \        cp {means} {output}/\n\
       operation catalogue: (bundle: FOLDER(Bundle)) -> FOLDER(Catalogue, seed: missing)\n\
      \    command:\n\
      \        sh -c 'ls \"$1\" > \"$1/index.txt\"' sh {output}\n\
       source mean: FILE(Mean, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product bundled: bundle(mean[vary: [site]])\n\
      \    path: \"out/bundled\"\n\
       product catalogued: catalogue(bundled)\n\
      \    path: \"out/catalogued\"\n"
      [ (Check, [ problems [ Problem.Seed_port { operation = "catalogue"; port = "missing" } ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "a_seed_is_not_a_file_input"
      "operation bundle: (means: MANY(FILE(Mean, ext: \".txt\"))) -> FOLDER(Bundle)\n\
      \    command:\n\
      \        cp {means} {output}/\n\
       operation catalogue: (bundle: FOLDER(Bundle), mean: FILE(Mean, ext: \".txt\")) -> \
       FOLDER(Catalogue, seed: mean)\n\
      \    command:\n\
      \        ls {output} {mean}\n\
       source mean: FILE(Mean, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product bundled: bundle(mean[vary: [site]])\n\
      \    path: \"out/bundled\"\n\
       product catalogued: catalogue(bundled, mean[same: [site]])\n"
      [ (Check, [ problems [ Problem.Seed_port { operation = "catalogue"; port = "mean" } ] ]) ];
    test ~sources:[] ~datasets:[] ~files:[ "in/dune.txt"; "in/dune.card" ] ~texts:[]
      "a_directory_view_has_members_and_no_job_of_its_own"
      "operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation pack: (mean: FILE(Text, ext: \".txt\"), card: FILE(Text, ext: \".txt\")) -> \
       VIEW(Pack)\n\
      \    \n\
       operation read_pack: (pack: VIEW(Pack)) -> FILE(Text, ext: \".txt\")\n\
      \    command:\n\
      \        cat {pack}/mean.txt {pack}/card.txt > {output}\n\
       source mean: FILE(Mean, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       source card: FILE(Text, ext: \".card\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product described: copy(mean)\n\
      \    path: \"pack/{site}/mean\"\n\
       operation copy_card: (x: FILE(Text, ext: \".card\")) -> FILE(Text, ext: \".txt\")\n\
      \    command: cp {x} {output}\n\
       product labelled: copy_card(card)\n\
      \    path: \"pack/{site}/card\"\n\
       product packed: pack(described, labelled)\n\
      \    path: \"pack/{site}\"\n\
       product read: read_pack(packed)\n\
      \    path: \"read/{site}\"\n"
      [
        ( Plan "data",
          [
            jobs 3;
            at "jobs.*.operation" "[\"copy\",\"copy_card\",\"read_pack\"]";
            at "jobs.2.inputs.pack.0.kind" "\"directory_view\"";
            at "jobs.2.inputs.pack.0.path" "\"pack/dune\"";
            at "jobs.2.inputs.pack.0.under" "\"output_root\"";
            at "jobs.2.inputs.pack.0.members.*.path" "[\"mean.txt\",\"card.txt\"]";
            at "jobs.2.depends_on" "[1,2]";
            at "jobs.0.outputs.output.id" "2";
            at "jobs.2.inputs.pack.0.members.*.id" "[2,3]";
            at "external_inputs.*.kind" "[\"file\",\"file\"]";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[] ~texts:[] "a_view_operation_has_no_command"
      "operation pack: (x: FILE(T, ext: \".txt\")) -> VIEW(Pack)\n    command: pack {x}\n"
      [
        ( Check,
          [
            parses
              [
                Ast.Syntax_error
                  "an operation needs exactly one of command, calculate or steps; a VIEW needs none";
              ];
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files:[ "in/dune.txt"; "in/dune.card" ] ~texts:[]
      "a_view_member_lies_inside_the_view"
      "operation copy: (x: FILE(ext: \".txt\")) -> FILE(ext: \".txt\")\n\
      \    command:\n\
      \        cp {x} {output}\n\
       operation pack: (mean: FILE(Text, ext: \".txt\"), card: FILE(Text, ext: \".txt\")) -> \
       VIEW(Pack)\n\
      \    \n\
       operation read_pack: (pack: VIEW(Pack)) -> FILE(Text, ext: \".txt\")\n\
      \    command:\n\
      \        cat {pack}/mean.txt {pack}/card.txt > {output}\n\
       source mean: FILE(Mean, ext: \".txt\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       source card: FILE(Text, ext: \".card\", dims: [site])\n\
      \    path: \"in/{site}\"\n\
       product described: copy(mean)\n\
      \    path: \"pack/{site}/mean\"\n\
       operation copy_card: (x: FILE(Text, ext: \".card\")) -> FILE(Text, ext: \".txt\")\n\
      \    command: cp {x} {output}\n\
       product labelled: copy_card(card)\n\
      \    path: \"cards/{site}\"\n\
       product packed: pack(described, labelled)\n\
      \    path: \"pack/{site}\"\n\
       product read: read_pack(packed)\n\
      \    path: \"read/{site}\"\n"
      [
        ( Plan "data",
          [
            problems
              [
                Problem.View_member_outside
                  { view = "packed"; member = "labelled"; path = "cards/dune.txt" };
              ];
          ] );
      ];
  ]
