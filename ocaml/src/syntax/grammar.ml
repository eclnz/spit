open Ast
open Span

let extension span =
  let append = starts "+." span in
  let value = if append then text (drop 1 span) else text span in
  if
    String.length value < 2
    || value.[0] <> '.'
    || List.exists (( = ) "")
         (String.split_on_char '.' (String.sub value 1 (String.length value - 1)))
    || not
         (String.for_all
            (function '.' | '-' | '_' | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' -> true | _ -> false)
            value)
  then at span (Invalid_extension (text span))
  else Ok (if append then Append value else Replace value)
