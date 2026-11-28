open Ast
open Span

let lines source =
  let n = String.length source in
  let rec loop start acc =
    if start > n then List.rev acc
    else
      let finish = Option.value (String.index_from_opt source start '\n') ~default:n in
      let span = { source; start; finish } in
      let trimmed = trim span in
      let indent = if empty trimmed then finish - start else trimmed.start - start in
      loop (finish + 1) ({ indent; span } :: acc)
  in
  loop 0 []

let ignored (line : line) =
  let span = trim line.span in
  empty span || starts "#" span
