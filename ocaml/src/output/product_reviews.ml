open Data
open Json

let bind resolved files used artifact_json =
  let checked = resolved.checked in
  if checked.reviews = [] then Ok []
  else
    let families = Array.make (Array.length checked.products) [] in
    let indexes = Array.init (Array.length checked.products) (fun _ -> Hashtbl.create 8) in
    Array.iteri
      (fun i (artifact : artifact) ->
        let id = Artifact_id.Artifact_id i and product = Product_id.index artifact.product in
        families.(product) <- id :: families.(product);
        Hashtbl.add indexes.(product) (Array.to_list (Array.map snd artifact.entities)) id)
      resolved.artifacts;
    read_list
      (fun (review : product_review) ->
        let candidate = product checked review.candidate in
        let* targets =
          read_list
            (fun id ->
              let entities = (artifact resolved id).entities in
              let+ evidence =
                read_list
                  (fun product_id ->
                    let evidence = product checked product_id in
                    let* key = project evidence.name evidence.dims entities in
                    match Hashtbl.find_opt indexes.(Product_id.index product_id) key with
                    | None ->
                        error ~span:review.span
                          (Problem.Review_evidence_missing
                             { product = candidate.name; evidence = evidence.name })
                    | Some found ->
                        if (artifact resolved found).producer = None then
                          Hashtbl.replace used found ();
                        Ok (artifact_json found))
                  review.evidence
              in
              Object
                ([ ("artifact", artifact_json id); ("input", Null) ]
                @ if evidence = [] then [] else [ ("evidence", List evidence) ]))
            (List.rev families.(Product_id.index review.candidate))
        in
        Ok
          (Object
             [
               ("name", Text candidate.name);
               ("kind", Text "review");
               ("file", option str (List.assoc_opt candidate.name files));
               ( "dimensions",
                 strings (Array.to_list (Array.map (symbol_text checked.symbols) candidate.dims)) );
               ("targets", List targets);
             ]))
      checked.reviews
