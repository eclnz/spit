module Gate_kind = struct
  type t = Check | Screen | Review | Flag
end

type span = { source : string; start : int; finish : int }

type 'a located = { span : span; value : 'a }

type reference = { namespace : string option; name : string }

type type_expr = Named of reference * type_expr list | Var of string

type type_def = { span : span; name : string; params : string list }

type types_mode = Standard | Strict

type use_decl = { span : span; names : string list option; from : string; alias : string option }

type expansion =
  | Port of string
  | Builtin of string
  | Property of string * string
  | Dimension of string * string
  | Function of string * string list

type command_part = Text of string located | Expand of expansion located

type word_role = Argument | Input_redirect | Output_redirect

type command_word = { span : span; parts : command_part list; quoted : bool; role : word_role }

type command = { span : span; words : command_word list }

type script = { span : span; indent : int; commands : command list }

type test = { name : string; params : string list; script : script }

type gate_def = Check of test | Screen of test | Review of string | Flag of string

type gate_use = {
  gate : reference;
  args : string list;
  arg_keys : string option list;
  negated : bool;
}

type placement = Dims of string list | Here

type extension = Replace of string | Append of string

type shape = File of extension option | Folder | Folder_from of string | View | Identities

type constraint_ = Min of int

type param = {
  span : span;
  name : string;
  many : bool;
  representation : shape;
  extensions : string list;
  typ : type_expr option;
  constraints : constraint_ list;
}

type output = { span : span; name : string option; typ : type_expr option; shape : shape }

type iteration =
  | Vary of string list
  | Each of string list
  | Same of string list
  | Where of (string * string) list
  | First of string
  | Last of string

type fate = Kept | Dropped

type arg = {
  span : span;
  artifact_span : span;
  key : string located option;
  artifact : reference;
  iterations : iteration located list;
  identities : fate option option;
}

type call = { span : span; callee_span : span; callee : reference; args : arg list }

type declared = { typ : type_expr option; dims : string list option }

type found = { typ : type_expr option; shape : shape; placement : placement }

type origin = Found of found | Made of int * int * declared option

type artifact = { span : span; name : string; origin : origin }

type operation_target = Every_operation | Named_operation of string

type artifact_target =
  | Every_artifact
  | Named_artifact of string
  | Output_of of string * string option
  | Input_of of string * string
  | Extension of string

type dimension_target = Every_dimension | Named_dimension of string

type tool_use = { tool : string; used : bool }

type value_shape = Digits | Year | Date

type path_property = Dir | Stem

type pattern_value =
  | Product_name
  | Stage_name
  | Entity_names
  | Dimension_name of string * value_shape option
  | Artifact_property of string * path_property
  | Entity_key
  | Entity_value

type pattern_part =
  | Pattern_text of string located
  | Pattern_value of pattern_value located
  | Pattern_optional of pattern_part list

type pattern = { span : span; segments : pattern_part list; suffix : string option }

type entity_format = { span : span; pattern : pattern; separator : string }

type entity_setting = Format of entity_format | Rename of string

module Setting = struct
  type t =
    | Command of operation_target * script
    | Verify of operation_target * script
    | Calculate of operation_target * string located
    | Resources of operation_target * (string * string) list
    | Uses of operation_target * tool_use list
    | Anchored of operation_target * bool
    | Path of artifact_target * pattern
    | Gate of Gate_kind.t * artifact_target * gate_use list
    | Product_review of string * string list
    | Ext of artifact_target * extension
    | Entities of dimension_target * entity_setting
end

type binding = {
  span : span;
  name_spans : span list;
  names : string list;
  call : call;
  declared : declared option;
  review : string list option;
}

type operation_decl = {
  span : span;
  name : string;
  params : param list;
  outputs : output list;
  body : binding list option;
}

type scope = {
  operations : operation_decl list;
  artifacts : artifact list;
  jobs : call list;
  settings : Setting.t located list;
  stages : stage list;
}

and stage = { name : string; scope : scope }

type pipeline = {
  types : types_mode option;
  root : string option;
  output_dir : string option;
  imports : use_decl list;
  type_defs : type_def list;
  dimensions : string list;
  tools : string list;
  gates : gate_def list;
  global : scope;
}

let gate_word = function
  | Gate_kind.Check -> "check"
  | Screen -> "screen"
  | Review -> "review"
  | Flag -> "flag"

type problem =
  | Syntax_error of string
  | Unclosed_quote of char
  | Unexpected_closing of char
  | Empty_list_item
  | Nesting_limit
  | Unexpected_text of string
  | Unclosed_bracket
  | Inline_comment
  | Missing_name of string
  | Default_used_as_name
  | Reserved_name of string
  | Invalid_name of string
  | Missing_separator of string * string
  | Missing_delimiters of char * char * string
  | Invalid_extension of string
  | Invalid_pattern of string
  | Empty_value
  | Invalid_placeholder of string
  | Shell_operator
  | Group_without_placeholder

type diagnostic = { span : span; problem : problem }

type line = { indent : int; span : span }

type template_part = Literal of span | Expansion of expansion located
