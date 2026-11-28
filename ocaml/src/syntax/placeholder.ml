open Ast
open Syntax_tree

let read (input : span) =
  if Span.empty input then Error { span = input; problem = Invalid_placeholder "" }
  else try Ok (Expression.parse input) with Invalid diagnostic -> Error diagnostic

let simple (value : expr) =
  match value.node with Name name when not (String.contains name '.') -> Some name | _ -> None

let subject = function [ { key = None; value } ] -> simple value | _ -> None

let named key (args : argument list) =
  List.find_map
    (fun (a : argument) -> match a.key with Some k when k.value = key -> Some a.value | _ -> None)
    args

let keys (args : argument list) =
  List.filter_map
    (fun (a : argument) -> Option.map (fun (k : string located) -> k.value) a.key)
    args
