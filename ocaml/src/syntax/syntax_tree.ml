type expr = { span : Ast.span; node : node }

and node =
  | Name of string
  | String of string
  | Number of string
  | Boolean of bool
  | Variable of string
  | Remove of expr
  | Call of expr * argument list
  | Select of expr * (string Ast.located * expr) list
  | List of expr list
  | Record of (string Ast.located * expr) list
  | Unary of string * expr
  | Binary of string * expr * expr
  | Group of expr
  | Parameters of argument list
  | Signature of argument list * expr

and argument = { key : string Ast.located option; value : expr }

type shell = { span : Ast.span; indent : int; payload : string }

type entry = {
  span : Ast.span;
  keyword : string Ast.located;
  names : string Ast.located list;
  default : bool;
  value : expr option;
  shell : shell option;
  children : entry list;
}

type document = { entries : entry list; diagnostics : Ast.diagnostic list }

exception Invalid of Ast.diagnostic

let fail span message = raise (Invalid { Ast.span; problem = Ast.Syntax_error message })

let make span node = { span; node }

let name value = match value.node with Name name -> Some name | _ -> None
