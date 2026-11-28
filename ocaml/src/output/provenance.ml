open Ast
open Data
open Json

type location = { file : int option; line : int }

type t = { calls : Json.t list; origins : Json.t array }

let ordered contracts sites =
  let children = Array.make (Array.length contracts + 1) [] in
  Array.iter
    (fun (call : composite_contract) ->
      let parent = Option.value call.parent ~default:(Array.length contracts) in
      children.(parent) <- call.index :: children.(parent))
    contracts;
  let compare_site a b =
    let by_file = compare sites.(a).file sites.(b).file in
    if by_file <> 0 then by_file else Int.compare contracts.(a).span.start contracts.(b).span.start
  in
  Array.iteri (fun i calls -> children.(i) <- List.sort compare_site calls) children;
  let pending = Stack.create () and result = ref [] in
  List.iter (fun call -> Stack.push call pending) (List.rev children.(Array.length contracts));
  while not (Stack.is_empty pending) do
    let call = Stack.pop pending in
    result := call :: !result;
    List.iter (fun child -> Stack.push child pending) (List.rev children.(call))
  done;
  List.rev !result

let bind (checked : checked) =
  let files =
    Array.of_list
      (List.map (fun (_, source) -> (source, Source.index source)) checked.pipeline.files)
  in
  let locate (span : span) =
    let file = Array.find_index (fun (source, _) -> source == span.source) files in
    let line =
      match file with
      | Some index -> fst (Source.position (snd files.(index)) span.start)
      | None -> 1
    in
    { file; line }
  in
  let contracts = Array.of_list checked.pipeline.contracts in
  let sites = Array.map (fun (call : composite_contract) -> locate call.span) contracts in
  let order = ordered contracts sites in
  let positions = Array.make (Array.length contracts) 0 in
  List.iteri (fun index original -> positions.(original) <- index) order;
  let call_id id = option (fun index -> Number positions.(index)) id in
  let location site =
    [ ("file", option (fun i -> Number i) site.file); ("line", Number site.line) ]
  in
  let calls =
    List.map
      (fun index ->
        let call = contracts.(index) in
        Object
          [
            ("operation", Text call.operation.name);
            ("instance", Text (List.hd call.outputs));
            ("parent", call_id call.parent);
            ("file", option (fun i -> Number i) (locate call.operation.span).file);
            ("at", Object (location sites.(index)));
          ])
      order
  in
  let origins =
    Array.map
      (fun (step : step) ->
        Object (("call", call_id step.origin.parent_call) :: location (locate step.origin.span)))
      checked.steps
  in
  { calls; origins }
