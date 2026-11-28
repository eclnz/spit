open Ast

let render_problem = function
  | Syntax_error message -> message
  | Unclosed_quote c -> Printf.sprintf "the quote `%c` is never closed" c
  | Unexpected_closing c -> Printf.sprintf "unexpected closing bracket `%c`" c
  | Empty_list_item -> "a comma-separated list has an empty item"
  | Nesting_limit -> "syntax may nest at most 128 levels deep"
  | Unexpected_text s -> Printf.sprintf "unexpected text after the expression: `%s`" s
  | Unclosed_bracket -> "a bracket opened here is never closed"
  | Inline_comment -> "a comment goes on a line of its own"
  | Missing_name s -> s ^ " needs a name"
  | Default_used_as_name -> "`default` is a prefix, not a name: write `default <keyword>: <value>`"
  | Reserved_name s -> Printf.sprintf "`%s` is a reserved word, so it can't be a name" s
  | Invalid_name s ->
      Printf.sprintf
        "`%s` is not a name: use letters, digits and `_`, starting with a letter or `_`" s
  | Missing_separator (s, t) -> Printf.sprintf "expected `%s` in `%s`" s t
  | Missing_delimiters (a, b, s) -> Printf.sprintf "expected `%c ... %c` in `%s`" a b s
  | Invalid_extension s -> Printf.sprintf "`%s` is not an extension: write `.ext` or `+.ext`" s
  | Invalid_pattern s -> "invalid pattern: " ^ s
  | Empty_value -> "a value must not be empty"
  | Invalid_placeholder s ->
      Printf.sprintf
        "invalid placeholder `%s`: a placeholder holds a name, such as `{output}`, or a built-in \
         call, such as `{DIR(output)}` or `{VALUE(days, dim: day)}`"
        s
  | Shell_operator -> "shell operators require an explicit shell command"
  | Group_without_placeholder ->
      "an optional group needs a placeholder; text in `[...]` alone is the same for every product, \
       so write it outside the group"
