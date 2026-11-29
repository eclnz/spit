open Ast
open Span

let read input =
  let cursor = ref input.start in
  let invalid start message = at (slice start !cursor input) (Invalid_pattern message) in
  let value span =
    let fail message = at span (Invalid_pattern message) in
    let* expr = Placeholder.read span in
    match expr.node with
    | Syntax_tree.Name _ -> (
        match Placeholder.simple expr with
        | Some name -> Ok (Dimension_name (name, None))
        | None -> fail "a path placeholder names a dimension, not a qualified reference")
    | Call ({ node = Name name; _ }, args) -> (
        match (name, args) with
        | "STAGE", [] -> Ok Stage_name
        | "PRODUCT", [] -> Ok Product_name
        | "ENTITIES", [] -> Ok Entity_names
        | ("DIR" | "STEM"), _ -> (
            match Placeholder.subject args with
            | Some artifact -> Ok (Artifact_property (artifact, if name = "DIR" then Dir else Stem))
            | None -> fail (name ^ " takes one artifact"))
        | ("DIGITS" | "YEAR" | "DATE"), _ -> (
            match Placeholder.subject args with
            | Some dim -> Ok (Dimension_name (dim, Shape.of_name (String.lowercase_ascii name)))
            | None -> fail (name ^ " takes one dimension"))
        | "SET", _ -> fail "SET is not supported yet"
        | _ -> fail ("`" ^ name ^ "` is not a path placeholder"))
    | _ -> fail "a placeholder holds a name or a built-in call"
  in
  let rec section depth optional =
    if depth > max_nesting then at input Nesting_limit
    else
      let rec loop acc =
        if !cursor = input.finish then
          if optional then invalid input.start "unclosed optional group" else Ok (List.rev acc)
        else
          let start = !cursor in
          match input.source.[!cursor] with
          | ']' ->
              incr cursor;
              if optional then Ok (List.rev acc) else invalid start "unexpected closing group"
          | '[' when optional ->
              incr cursor;
              invalid start "optional groups do not nest"
          | '[' ->
              incr cursor;
              let* parts = section (depth + 1) true in
              if List.exists (function Pattern_value _ -> true | _ -> false) parts then
                loop (Pattern_optional parts :: acc)
              else at (slice start !cursor input) Group_without_placeholder
          | '{' -> (
              incr cursor;
              match String.index_from_opt input.source !cursor '}' with
              | Some finish when finish < input.finish ->
                  let location = slice !cursor finish input in
                  cursor := finish + 1;
                  let* parsed = value location in
                  loop (Pattern_value { span = location; value = parsed } :: acc)
              | _ -> invalid start "unclosed placeholder")
          | '}' ->
              incr cursor;
              invalid start "unexpected closing placeholder"
          | _ ->
              while
                !cursor < input.finish
                && not (List.mem input.source.[!cursor] [ '['; ']'; '{'; '}' ])
              do
                incr cursor
              done;
              let span = slice start !cursor input in
              loop (Pattern_text { span; value = text span } :: acc)
      in
      loop []
  in
  let+ parts = section 0 false in
  { span = input; segments = parts; suffix = None }

let path input = read input
