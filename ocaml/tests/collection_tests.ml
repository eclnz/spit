open Plan_support

let pipeline gates =
  gates
  ^ {|source first: FILE(Text, ext: ".txt", dims: [sub, ses])
    path: "first/{sub}/{ses}"
source second: FILE(Text, ext: ".txt", dims: [ses, sub])
    path: "second/{ses}/{sub}"
operation merge: (left: MANY(FILE(Text, ext: ".txt")), right: MANY(FILE(Text, ext: ".txt"))) -> FILE(Text, ext: ".txt")
    command: cat {left} {right} > {output}
product total: merge(first[vary: [sub, ses]], second[vary: [ses, sub]])
    path: "total"
|}

let complete = [ "first/01/b.txt"; "first/02/a.txt"; "second/b/01.txt"; "second/a/02.txt" ]

let tests =
  [
    test "paired_collections_accept_reversed_dimension_and_member_order" (pipeline "")
      ~files:complete
      [ plan [ jobs 1; at "jobs.0.collection.varied" {|["sub","ses"]|} ] ];
    test "a_review_defers_each_missing_pair_in_canonical_dimension_order"
      (pipeline "review: looked_at\n")
      ~files:[ "first/01/b.txt"; "first/02/a.txt"; "second/b/01.txt"; "second/c/03.txt" ]
      [
        plan
          [
            jobs 1;
            at "jobs.0.collection.varied" {|["sub","ses"]|};
            at "jobs.0.missing.*.member" {|[["02","a"],["03","c"]]|};
          ];
      ];
    test "a_screen_defers_a_missing_pair"
      (pipeline "screen usable:\n    command: test -s {ARTIFACT()}\n")
      ~files:[ "first/01/b.txt"; "first/02/a.txt"; "second/b/01.txt" ]
      [ plan [ jobs 1; at "jobs.0.missing.*.member" {|[["02","a"]]|} ] ];
    test "a_check_does_not_defer_a_missing_pair"
      (pipeline "check usable:\n    command: test -s {ARTIFACT()}\n")
      ~files:[ "first/01/b.txt"; "first/02/a.txt"; "second/b/01.txt" ]
      [
        plan
          [
            problem
              (Problem.Parallel_members
                 { operation = "merge"; holder = "left"; other = "right"; member = "sub=02,ses=a" });
          ];
      ];
  ]
