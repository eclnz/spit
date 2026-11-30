open Plan_support

let pipeline ?(args = "copied[vary: [sub]], IDENTITIES(copied[vary: [sub]], status: dropped)")
    report =
  "flag: motion\n\
   source raw: FILE(Text, ext: \".txt\", dims: [sub], flag: [motion])\n\
  \    path: \"input/{sub}\"\n\
   operation copy: (input: FILE(Text, ext: \".txt\")) -> FILE(Text, ext: \".txt\")\n\
  \    command: cp {input} {output}\n\
   operation report: (items: MANY(FILE(Text, ext: \".txt\")), roster: IDENTITIES) -> FILE(Text, \
   ext: \".txt\")\n\
  \    command: tally {items} " ^ report
  ^ " {output}\nproduct copied: copy(raw)\n    path: \"out/{sub}\"\nproduct all: report(" ^ args
  ^ ")\n    path: \"all\"\n"

let files = [ "input/01.txt"; "input/02.txt" ]

let tests =
  [
    test ~sources:[] ~datasets:[] ~files ~texts:[]
      "an_identity_port_lists_its_products_members_apart_from_the_jobs_files"
      (pipeline "{JOIN(VALUE(roster, dim: sub))} {JOIN(REASON(roster), separator: \";\")}")
      [
        ( Plan "data",
          [
            at "jobs.2.inputs.items.*.path" "[\"out/01.txt\",\"out/02.txt\"]";
            at "jobs.2.identities.roster.product" "\"copied\"";
            at "jobs.2.identities.roster.status" "\"dropped\"";
            at "jobs.2.identities.roster.dimensions" "[\"sub\"]";
            at "jobs.2.identities.roster.members.*.entities.sub" "[\"01\",\"02\"]";
            at "jobs.2.collection.ports" "[0]";
            at "jobs.2.depends_on" "[1,2]";
            at "jobs.2.commands.0.command.3.0.identities" "\"roster\"";
            at "jobs.2.commands.0.command.3.0.join.dim" "\"sub\"";
            at "jobs.2.commands.0.command.4.0.join" "\"reason\"";
            at "jobs.2.commands.0.command.4.0.separator" "\";\"";
          ] );
      ];
    test ~sources:[] ~datasets:[] ~files ~texts:[] "an_identity_port_is_not_read_as_files"
      (pipeline "{roster}")
      [ (Check, [ problems [ Problem.Identities_read "roster" ] ]) ];
    test ~sources:[] ~datasets:[] ~files ~texts:[] "reason_reads_only_an_identity_port"
      (pipeline "{JOIN(REASON(items))}")
      [ (Check, [ problems [ Problem.Identity_field "items" ] ]) ];
    test ~sources:[] ~datasets:[] ~files ~texts:[] "an_identity_port_takes_identities_not_files"
      (pipeline ~args:"copied[vary: [sub]], copied[vary: [sub]]" "{LIST(roster)}")
      [
        (Check, [ problems [ Problem.Identities_argument { port = "roster"; identities = true } ] ]);
      ];
    test ~sources:[] ~datasets:[] ~files ~texts:[] "a_file_port_takes_files_not_identities"
      (pipeline
         ~args:"IDENTITIES(copied[vary: [sub]]), IDENTITIES(copied[vary: [sub]], status: dropped)"
         "{LIST(roster)}")
      [
        (Check, [ problems [ Problem.Identities_argument { port = "items"; identities = false } ] ]);
      ];
  ]
