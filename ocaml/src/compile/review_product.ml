open Ast
open Data

let declarations checked =
  let pending = Stack.create () and found = ref [] in
  Stack.push checked.pipeline.syntax.global pending;
  while not (Stack.is_empty pending) do
    let scope = Stack.pop pending in
    List.iter
      (fun (setting : Setting.t located) ->
        match setting.value with
        | Product_review (name, evidence) -> found := (name, evidence, setting.span) :: !found
        | _ -> ())
      scope.settings;
    List.iter (fun (stage : stage) -> Stack.push stage.scope pending) (List.rev scope.stages)
  done;
  List.rev !found

let cycles checked reviews =
  let count = Array.length checked.steps in
  let producers = Array.make (Array.length checked.products) None in
  Array.iteri
    (fun i (step : step) ->
      Array.iter (fun id -> producers.(Product_id.index id) <- Some i) step.outputs)
    checked.steps;
  let reviews = Array.of_list reviews in
  let gates = Array.make (Array.length checked.products) [] in
  Array.iteri
    (fun i review ->
      gates.(Product_id.index review.candidate) <-
        (count + i) :: gates.(Product_id.index review.candidate))
    reviews;
  let needs = Array.make (count + Array.length reviews) [] in
  let producer id = Option.to_list producers.(Product_id.index id) in
  Array.iteri
    (fun i (step : step) -> needs.(i) <- Array.to_list step.inputs |> List.concat_map producer)
    checked.steps;
  let exemptions = Array.init (Array.length reviews) (fun _ -> Hashtbl.create 8) in
  Array.iteri
    (fun i review ->
      let evidence = List.concat_map producer review.evidence in
      needs.(count + i) <- producer review.candidate @ evidence;
      let pending = Stack.create () in
      List.iter (fun node -> Stack.push node pending) evidence;
      while not (Stack.is_empty pending) do
        let node = Stack.pop pending in
        if not (Hashtbl.mem exemptions.(i) node) then (
          Hashtbl.add exemptions.(i) node ();
          List.iter (fun need -> Stack.push need pending) needs.(node))
      done)
    reviews;
  Array.iteri
    (fun i (step : step) ->
      Array.iter
        (fun id ->
          List.iter
            (fun gate ->
              if not (Hashtbl.mem exemptions.(gate - count) i) then needs.(i) <- gate :: needs.(i))
            gates.(Product_id.index id))
        step.inputs)
    checked.steps;
  let remaining = Array.map List.length needs and readers = Array.make (Array.length needs) [] in
  Array.iteri
    (fun i prerequisites -> List.iter (fun n -> readers.(n) <- i :: readers.(n)) prerequisites)
    needs;
  let ready = Queue.create () in
  Array.iteri (fun i n -> if n = 0 then Queue.add i ready) remaining;
  while not (Queue.is_empty ready) do
    List.iter
      (fun i ->
        remaining.(i) <- remaining.(i) - 1;
        if remaining.(i) = 0 then Queue.add i ready)
      readers.(Queue.take ready)
  done;
  match Array.find_index (( <> ) 0) remaining with
  | None -> Ok ()
  | Some start ->
      let pending = ref start and seen = Hashtbl.create 8 and chain = ref [] in
      while not (Hashtbl.mem seen !pending) do
        Hashtbl.add seen !pending ();
        chain := !pending :: !chain;
        pending := List.find (fun n -> remaining.(n) <> 0) needs.(!pending)
      done;
      let name i =
        if i < count then (product checked checked.steps.(i).outputs.(0)).name
        else "review `" ^ (product checked reviews.(i - count).candidate).name ^ "`"
      in
      error (Problem.Review_dependency_cycle (List.map name (List.rev !chain)))

let check checked =
  let* reviews =
    read_list
      (fun (name, evidence, span) ->
        match Hashtbl.find_opt checked.names name with
        | None -> error ~span (Problem.Review_unknown name)
        | Some candidate ->
            let target = product checked candidate in
            let+ evidence =
              read_list
                (fun name ->
                  match Hashtbl.find_opt checked.names name with
                  | None ->
                      error ~span
                        (Problem.Review_evidence_unknown { product = target.name; evidence = name })
                  | Some id -> (
                      let found = product checked id in
                      match
                        Array.find_opt (fun dim -> not (has_dim target.dims dim)) found.dims
                      with
                      | None -> Ok id
                      | Some dim ->
                          error ~span
                            (Problem.Review_evidence_dimension
                               {
                                 product = target.name;
                                 evidence = name;
                                 dimension = symbol_text checked.symbols dim;
                               })))
                evidence
            in
            { candidate; evidence; span })
      (declarations checked)
  in
  let+ () = if reviews = [] then Ok () else cycles checked reviews in
  { checked with reviews }
