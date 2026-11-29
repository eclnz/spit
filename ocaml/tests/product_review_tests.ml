open Plan_support

let operations =
  {|operation fit: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
operation plot: (a: FILE(Text, ext: ".txt"), b: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cat {a} {b} > {output}
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "raw/{sub}"
default path: "out/{PRODUCT()}/{sub}"
|}

let tests =
  [
    test "reviews_inside_repeated_composites_keep_their_own_evidence" ~files:[ "raw/01.txt" ]
      (operations
     ^ {|operation prepare: (input: FILE(Text, ext: ".txt")) -> (image: FILE(Text, ext: ".txt"))
    steps:
        product image: fit(input)
            review: [figures]
        product figures: plot(image, image)
product first: prepare(raw)
product second: prepare(raw)
|}
      )
      [
        plan
          [
            jobs 4;
            at "reviews.*.name" {|["first","second"]|};
            at "reviews.0.targets.0.evidence.*.product" {|["first::figures"]|};
            at "reviews.1.targets.0.evidence.*.product" {|["second::figures"]|};
          ];
      ];
    test "each_review_candidate_requires_its_matching_evidence"
      ~files:[ "raw/01.txt"; "proof/02.txt" ]
      (operations
     ^ {|source proof: FILE(Text, ext: ".txt", dims: [sub])
    path: "proof/{sub}"
product made: fit(raw)
    review: [proof]
|}
      )
      [
        plan [ problem (Problem.Review_evidence_missing { product = "made"; evidence = "proof" }) ];
      ];
    test "review_evidence_can_need_an_independent_review"
      (operations
     ^ {|product a: fit(raw)
    review: [a_figures]
product b: fit(raw)
    review: true
product a_figures: plot(a, b)
product b_figures: plot(b, a)
|}
      )
      [ check [] ];
    test "mutually_waiting_review_evidence_is_a_compile_error"
      (operations
     ^ {|product a: fit(raw)
    review: [a_figures]
product b: fit(raw)
    review: [b_figures]
product a_figures: plot(a, b)
product b_figures: plot(b, a)
|}
      )
      [
        check
          [
            problem
              (Problem.Review_dependency_cycle
                 [ "a_figures"; "review `b`"; "b_figures"; "review `a`" ]);
          ];
      ];
  ]
