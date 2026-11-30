open Ast
open Data
module T = Syntax_tree
module R = Recipe_rules

type t = {
  pipeline : string;
  tools : string option;
  root : string option;
  output : string option;
  paths : (string * pattern) list;
  reviews : (string * string) list;
  flags : (string * string) list;
  contexts : pattern option;
  default : pattern option;
  rules : R.rules;
}

let literal = Pipeline_lower.literal

let call_fields value name parameters = Schema.fields value name parameters

let required (value : T.expr) key fields = Schema.required value.T.span key fields

let dims value = List.map Schema.name_value (Schema.list_value value)

let pairs value =
  List.map
    (fun ((key : string located), value) -> (key.value, literal value))
    (Schema.record_value value)

let condition (value : T.expr) =
  match value.node with
  | T.Binary (operator, count, limit) -> (
      let comparison =
        match operator with
        | "<" -> R.Lt
        | "<=" -> Le
        | "==" -> Eq
        | "!=" -> Ne
        | ">=" -> Ge
        | ">" -> Gt
        | _ -> T.fail value.span "expected a comparison"
      in
      let number = Schema.integer limit in
      let fields = call_fields count "COUNT" [ "artifact" ] in
      let artifact = required count "artifact" fields in
      match artifact.node with
      | T.Call ({ node = Name "CONTEXTS"; _ }, _) ->
          let fields = call_fields artifact "CONTEXTS" [ "dims" ] in
          R.Contexts { dims = dims (required artifact "dims" fields); comparison; value = number }
      | T.Select (source, [ ({ value = "where"; _ }, values) ]) ->
          R.Count
            { source = Schema.name_value source; values = pairs values; comparison; value = number }
      | T.Select _ -> T.fail artifact.span "a recipe counts artifacts selected with where: only"
      | _ ->
          R.Count { source = Schema.name_value artifact; values = []; comparison; value = number })
  | _ -> T.fail value.span "a condition compares a COUNT(...) with a number"

let origin (entry : T.entry) =
  let reason =
    Option.map
      (fun child -> Schema.text_value (Schema.entry_value child))
      (List.find_opt (fun c -> c.T.keyword.value = "reason") entry.children)
  in
  let line = fst (Source.position (Source.index entry.span.source) entry.span.start) in
  { R.text = Span.text entry.span; line; reason }

let parse source =
  let document = Parser.document ~kind:Schema.Recipe source in
  match document.diagnostics with
  | diagnostic :: _ -> Inventory.syntax "recipe" (Error diagnostic)
  | [] -> (
      try
        let pipeline = ref None and tools = ref None and root = ref None and output = ref None in
        let paths = ref [] and reviews = ref [] and flags = ref [] in
        let contexts = ref None and default = ref None in
        let exclusions = ref [] and preferences = ref [] and requirements = ref [] in
        List.iter
          (fun (entry : T.entry) ->
            let text () = Schema.text_value (Schema.entry_value entry) in
            match entry.keyword.value with
            | "pipeline" -> pipeline := Some (text ())
            | "tools" -> tools := Some (text ())
            | "root" -> root := Some (text ())
            | "output" -> output := Some (text ())
            | "review" -> reviews := (Schema.one_name entry, text ()) :: !reviews
            | "flag" -> flags := (Schema.one_name entry, text ()) :: !flags
            | "inputs" ->
                List.iter
                  (fun (child : T.entry) ->
                    let raw = Schema.text_value (Schema.entry_value child) in
                    let pattern = Pipeline_lower.string_pattern (Schema.entry_value child) raw in
                    match child.keyword.value with
                    | "contexts" -> contexts := Some pattern
                    | "default" -> default := Some pattern
                    | name -> paths := (name, pattern) :: !paths)
                  entry.children
            | "prefer" ->
                let glob = text () in
                preferences := { R.glob; origin = origin entry } :: !preferences
            | ("exclude" | "require") as keyword -> (
                let value = Schema.entry_value entry in
                let origin = origin entry in
                match value.node with
                | T.Select (artifact, [ ({ value = "where"; _ }, values) ]) when keyword = "exclude"
                  ->
                    exclusions :=
                      R.Artifact
                        { product = Schema.name_value artifact; values = pairs values; origin }
                      :: !exclusions
                | T.Select _ -> T.fail value.span "an exclusion selects artifacts with where: only"
                | _ -> (
                    let name, _ = Schema.call value in
                    match name with
                    | "GROUPS" ->
                        let fields = call_fields value name [ "dims"; "when" ] in
                        let dims = dims (required value "dims" fields)
                        and condition = condition (required value "when" fields) in
                        if keyword = "require" then
                          requirements := { R.dims; condition; origin } :: !requirements
                        else exclusions := R.Where { dims; condition; origin } :: !exclusions
                    | "GROUP" when keyword = "exclude" ->
                        let fields = call_fields value name [ "values" ] in
                        exclusions :=
                          R.Group { values = pairs (required value "values" fields); origin }
                          :: !exclusions
                    | _ ->
                        T.fail value.span
                          "expected GROUPS(...) for a requirement, or a selection, GROUP(...) or \
                           GROUPS(...) for an exclusion"))
            | _ -> ())
          document.entries;
        match !pipeline with
        | None -> error Problem.Recipe_needs_pipeline
        | Some pipeline ->
            Ok
              {
                pipeline;
                tools = !tools;
                root = !root;
                output = !output;
                paths = List.rev !paths;
                reviews = List.rev !reviews;
                flags = List.rev !flags;
                contexts = !contexts;
                default = !default;
                rules =
                  {
                    R.exclusions = List.rev !exclusions;
                    preferences = List.rev !preferences;
                    requirements = List.rev !requirements;
                  };
              }
      with T.Invalid diagnostic -> Inventory.syntax "recipe" (Error diagnostic))
