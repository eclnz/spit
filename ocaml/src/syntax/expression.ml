open Ast
open Span
open Syntax_tree

let joined (left : span) (right : span) = { left with finish = right.finish }

let at_token token node = make token.Lexer.span node

let symbol state = match (Lexer.peek state).kind with Lexer.Symbol s -> Some s | _ -> None

let comparisons = [ "=="; "!="; "<"; "<="; ">"; ">=" ]

let rec expression depth state : expr =
  let (left : expr) = sum depth state in
  match symbol state with
  | Some op when List.mem op comparisons -> (
      ignore (Lexer.take state);
      let (right : expr) = sum depth state in
      let value = make (joined left.span right.span) (Binary (op, left, right)) in
      match symbol state with
      | Some op when List.mem op comparisons ->
          fail (Lexer.peek state).span "comparisons cannot be chained"
      | _ -> value)
  | _ -> left

and binary depth state next operators : expr =
  let (first : expr) = next depth state in
  let rec loop (left : expr) =
    match symbol state with
    | Some op when List.mem op operators ->
        ignore (Lexer.take state);
        let (right : expr) = next depth state in
        loop (make (joined left.span right.span) (Binary (op, left, right)))
    | _ -> left
  in
  loop first

and sum depth state : expr = binary depth state product [ "+"; "-" ]

and product depth state : expr = binary depth state unary [ "*"; "/" ]

and unary depth state : expr =
  if depth > max_nesting then fail (Lexer.peek state).span "expression nesting exceeds 128";
  match symbol state with
  | Some (("+" | "-") as op) ->
      let token = Lexer.take state in
      let value = unary (depth + 1) state in
      make (joined token.span value.span) (Unary (op, value))
  | _ -> primary depth state

and reference state (first : string located) : expr =
  let names = ref [ first.Ast.value ] in
  let span = ref first.span in
  while Lexer.accept state "." do
    let next = Lexer.identifier state in
    names := next.value :: !names;
    span := joined !span next.span
  done;
  make !span (Name (String.concat "." (List.rev !names)))

and items : 'a. int -> Lexer.t -> string -> (int -> Lexer.t -> 'a) -> 'a list =
 fun depth state closing read ->
  let rec loop acc =
    if Lexer.accept state closing then List.rev acc
    else
      let item = read depth state in
      if Lexer.accept state closing then List.rev (item :: acc)
      else (
        Lexer.expect state ",";
        loop (item :: acc))
  in
  loop []

and argument depth state : argument =
  let value = expression (depth + 1) state in
  if Lexer.accept state ":" then
    match value.node with
    | Name key when not (String.contains key '.') ->
        let key = Some { Ast.span = value.span; value = key } in
        { key; value = expression (depth + 1) state }
    | _ -> fail value.span "a named argument needs a simple name"
  else { key = None; value }

and field depth state =
  let key = Lexer.identifier state in
  Lexer.expect state ":";
  (key, expression (depth + 1) state)

and primary depth state : expr =
  let token = Lexer.take state in
  match token.kind with
  | Lexer.Text text -> at_token token (String text)
  | Numeric text -> at_token token (Number text)
  | Ident (("true" | "false") as name) -> at_token token (Boolean (name = "true"))
  | Ident name ->
      let callee = reference state { Ast.span = token.span; value = name } in
      if Lexer.accept state "(" then
        let args = items (depth + 1) state ")" argument in
        make (slice token.span.start state.cursor token.span) (Call (callee, args))
      else if Lexer.accept state "[" then
        let fields = items (depth + 1) state "]" field in
        make (slice token.span.start state.cursor token.span) (Select (callee, fields))
      else callee
  | Symbol "$" ->
      let name = Lexer.identifier state in
      make (joined token.span name.span) (Variable name.value)
  | Symbol "!" ->
      let first = Lexer.identifier state in
      let value = reference state first in
      let value =
        if Lexer.accept state "(" then
          let args = items (depth + 1) state ")" argument in
          make (slice value.span.start state.cursor value.span) (Call (value, args))
        else value
      in
      make (joined token.span value.span) (Remove value)
  | Symbol "[" ->
      let values = items (depth + 1) state "]" expression in
      make (slice token.span.start state.cursor token.span) (List values)
  | Symbol "{" ->
      let fields = items (depth + 1) state "}" field in
      make (slice token.span.start state.cursor token.span) (Record fields)
  | Symbol "(" -> (
      let args = items (depth + 1) state ")" argument in
      let span = slice token.span.start state.cursor token.span in
      match args with
      | [ { key = None; value } ] -> make span (Group value)
      | _ -> make span (Parameters args))
  | _ -> fail token.span "expected an expression"

let read_signature state =
  let start = (Lexer.peek state).span in
  Lexer.expect state "(";
  let params = items 0 state ")" argument in
  Lexer.expect state "->";
  let result = expression 0 state in
  make (joined start result.span) (Signature (params, result))

let parse ?(signature = false) input =
  let state = Lexer.create input in
  let value = if signature then read_signature state else expression 0 state in
  Lexer.finish state;
  value
