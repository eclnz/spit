open Ast
open Span
open Syntax_tree

type file_kind = Pipeline | Recipe | Environment

let require (value : expr) message = fail value.span message

let text_value (value : expr) =
  match value.node with String s -> s | _ -> require value "expected quoted text"

let name_value (value : expr) =
  match value.node with Name s -> s | _ -> require value "expected a reference"

let list_value (value : expr) =
  match value.node with
  | List xs -> xs
  | _ -> require value "expected a list, including for one item"

let record_value (value : expr) =
  match value.node with Record xs -> xs | _ -> require value "expected a record"

let number_value (value : expr) =
  match value.node with Number s -> s | _ -> require value "expected a number"

let bool_value (value : expr) =
  match value.node with Boolean b -> b | _ -> require value "expected true or false"

let integer value =
  let raw = number_value value in
  match int_of_string_opt raw with
  | Some n when n >= 0 -> n
  | _ -> require value "expected a nonnegative integer"

let literal (value : expr) =
  match value.node with
  | String _ | Number _ | Unary ("-", { node = Number _; _ }) -> ()
  | _ -> require value "expected quoted text or a number"

let each_name value = List.iter (fun v -> ignore (name_value v)) (list_value value)

let each_text value = List.iter (fun v -> ignore (text_value v)) (list_value value)

let duplicate span first key =
  let line, column = Source.position (Source.index first.source) first.start in
  fail span
    (Printf.sprintf "`%s` supplied twice; first supplied at line %d, column %d" key line column)

let unique values =
  let seen = Hashtbl.create 8 in
  List.iter
    (fun (key : string located) ->
      match Hashtbl.find_opt seen key.value with
      | Some first -> duplicate key.span first key.value
      | None -> Hashtbl.add seen key.value key.span)
    values

let arguments args =
  let named = ref false and keys = ref [] in
  List.iter
    (fun (arg : argument) ->
      match arg.key with
      | None when !named -> fail arg.value.span "positional arguments must precede named arguments"
      | None -> ()
      | Some key ->
          named := true;
          keys := key :: !keys)
    args;
  unique (List.rev !keys)

let bind span parameters args =
  arguments args;
  (match
     List.filteri (fun i _ -> i >= 1) (List.filter (fun (a : argument) -> a.key = None) args)
   with
  | (extra : argument) :: _ ->
      fail extra.value.span "a built-in takes one positional subject; name every other argument"
  | [] -> ());
  let position = ref 0 and seen = Hashtbl.create 8 and bound = ref [] in
  List.iter
    (fun (arg : argument) ->
      let key, key_span =
        match arg.key with
        | Some key ->
            if not (List.mem key.value parameters) then
              fail key.span ("unknown argument `" ^ key.value ^ "`");
            (key.value, key.span)
        | None ->
            if !position >= List.length parameters then
              fail arg.value.span "too many positional arguments";
            let key = List.nth parameters !position in
            incr position;
            (key, arg.value.span)
      in
      (match Hashtbl.find_opt seen key with
      | Some first -> duplicate key_span first key
      | None -> Hashtbl.add seen key key_span);
      bound := (key, arg.value) :: !bound)
    args;
  ignore span;
  List.rev !bound

let required span key fields =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> fail span ("missing required argument `" ^ key ^ "`")

let optional key check fields = Option.iter check (List.assoc_opt key fields)

let call (value : expr) =
  match value.node with
  | Call ({ node = Name name; _ }, args) -> (name, args)
  | _ -> require value "expected a function call"

let fields (value : expr) name parameters =
  let found, args = call value in
  if found <> name then require value ("expected " ^ name ^ "(...)");
  bind value.span parameters args

let rec type_value (value : expr) =
  let named name =
    let leaf = List.hd (List.rev (String.split_on_char '.' name)) in
    if
      leaf = ""
      || (not (upper leaf.[0]))
      || List.mem leaf [ "FILE"; "FOLDER"; "VIEW"; "MANY"; "ENTITY_FORMAT" ]
    then require value "expected a data type starting with a capital letter"
  in
  match value.node with
  | Variable _ -> ()
  | Name name -> named name
  | Call ({ node = Name name; _ }, args) ->
      named name;
      List.iter
        (fun (arg : argument) ->
          if arg.key <> None then require arg.value "type arguments are positional";
          type_value arg.value)
        args
  | _ -> require value "expected a data type"

let rec gate value =
  let check_name v = ignore (name_value v) in
  match value.node with
  | Name _ -> ()
  | Remove value -> gate value
  | Call (callee, args) ->
      check_name callee;
      List.iter (fun (a : argument) -> literal a.value) args
  | _ -> require value "expected a gate name or a gate call"

let gates value = List.iter gate (list_value value)

let tools value =
  List.iter
    (fun v ->
      match v.node with Remove value -> ignore (name_value value) | _ -> ignore (name_value v))
    (list_value value)

let rec extension ?(list = false) value =
  match value.node with
  | List values when list ->
      if values = [] then require value "a list of extensions needs at least one";
      List.iter (fun v -> extension v) values
  | _ -> (
      let text = text_value value in
      let span = { source = text; start = 0; finish = String.length text } in
      match Grammar.extension span with
      | _ when text = "" -> ()
      | Ok (Replace _) -> ()
      | _ -> require value "expected an extension such as \".csv\" or \".nii.gz\"")

let rec descriptor context value =
  match value.node with
  | Name "IDENTITIES" ->
      if context <> `Input then require value "IDENTITIES is only valid on input ports"
  | _ -> called_descriptor context value

and called_descriptor context value =
  let name, args = call value in
  if name = "MANY" then (
    if context <> `Input then require value "MANY is only valid on input ports";
    let fields = bind value.span [ "description"; "min" ] args in
    let inner = required value.span "description" fields in
    (match inner.node with
    | Call ({ node = Name "MANY"; _ }, _) -> require inner "collections cannot nest"
    | _ -> ());
    descriptor context inner;
    optional "min"
      (fun v -> if integer v < 1 then require v "a collection minimum must be positive")
      fields)
  else
    let parameters =
      match name with
      | "FILE" -> [ "type"; "ext"; "dims"; "under"; "check"; "screen"; "review"; "flag" ]
      | "FOLDER" -> [ "type"; "dims"; "seed"; "check"; "screen"; "review"; "flag" ]
      | "VIEW" -> [ "type" ]
      | _ -> require value "expected FILE(...), FOLDER(...), VIEW(...) or IDENTITIES"
    in
    if context = `Source && name = "VIEW" then require value "a source cannot be a VIEW";
    let fields = bind value.span parameters args in
    optional "type" type_value fields;
    optional "ext" (extension ~list:(context = `Input)) fields;
    if name = "FILE" && context <> `Output && not (List.mem_assoc "ext" fields) then
      require value "file sources and input ports must state their extension explicitly";
    List.iter (fun key -> optional key gates fields) [ "check"; "screen"; "review"; "flag" ];
    optional "dims"
      (fun v ->
        if context <> `Source then require v "dimensions belong to sources or products, not ports";
        each_name v)
      fields;
    optional "under"
      (fun v ->
        if context <> `Source || text_value v <> "pipeline" then
          require v "under is only \"pipeline\" on a source")
      fields;
    optional "seed"
      (fun v ->
        if context <> `Output then require v "seed is only valid on folder outputs";
        ignore (name_value v))
      fields

let selection_keys = [ "vary"; "each"; "same"; "where"; "first"; "last" ]

let rec selection value =
  match value.node with
  | Call ({ node = Name "IDENTITIES"; _ }, args) ->
      let fields = bind value.span [ "of"; "status" ] args in
      let inner = required value.span "of" fields in
      (match inner.node with
      | Call _ -> require inner "IDENTITIES takes a source or product, with any selection"
      | _ -> selection inner);
      optional "status"
        (fun v ->
          match name_value v with
          | "kept" | "dropped" -> ()
          | _ -> require v "an identity port's status is `kept` or `dropped`")
        fields
  | Name _ -> ()
  | Select ({ node = Name _; _ }, fields) ->
      unique (List.map fst fields);
      List.iter
        (fun ((key : string located), setting) ->
          match key.value with
          | "where" -> List.iter (fun (_, v) -> literal v) (record_value setting)
          | "first" | "last" -> ignore (name_value setting)
          | "vary" | "each" | "same" -> each_name setting
          | other ->
              fail key.span
                ("unknown selection key `" ^ other ^ "`; use " ^ String.concat ", " selection_keys))
        fields;
      let modes =
        List.filter
          (fun mode -> List.exists (fun ((k : string located), _) -> k.value = mode) fields)
          [ "same"; "first"; "last" ]
      in
      if List.length modes > 1 then require value "conflicting matching selections"
  | Select _ -> require value "only a source or product can be selected"
  | Call _ -> require value "operation calls cannot nest; declare an intermediate product"
  | _ -> require value "expected an artifact reference or selection"

let rec numeric value =
  match value.node with
  | Number _ | Name _ -> ()
  | Unary (("+" | "-"), v) | Group v -> numeric v
  | Binary (("+" | "-" | "*" | "/"), a, b) ->
      numeric a;
      numeric b
  | Call ({ node = Name name; _ }, args)
    when List.mem name [ "ROUND"; "MIN"; "MAX"; "ABS"; "SQRT"; "EXP"; "LOG" ] ->
      let parameters = if name = "ROUND" then [ "value"; "digits" ] else [ "value" ] in
      let fields = bind value.span parameters args in
      List.iter
        (fun key ->
          let v = required value.span key fields in
          if key = "digits" then ignore (integer v)
          else if List.mem name [ "MIN"; "MAX" ] then
            match list_value v with
            | [] | [ _ ] -> require v "MIN and MAX compare a list of at least two values"
            | values -> List.iter numeric values
          else numeric v)
        parameters
  | Call ({ node = Name "COUNT"; _ }, args) -> (
      let fields = bind value.span [ "artifact" ] args in
      let artifact = required value.span "artifact" fields in
      match artifact.node with
      | Call ({ node = Name "CONTEXTS"; _ }, args) ->
          let fields = bind artifact.span [ "dims" ] args in
          each_name (required artifact.span "dims" fields)
      | _ -> selection artifact)
  | _ -> require value "expected a numeric expression"

let condition value =
  match value.node with
  | Binary (op, left, right) when List.mem op Expression.comparisons ->
      numeric left;
      numeric right
  | Boolean _ -> ()
  | _ -> require value "a condition compares a COUNT(...) with a number"

let path value =
  match value.node with
  | String _ -> ()
  | _ -> require value "a path rule is a quoted template, such as \"{PRODUCT()}[/{ENTITIES()}]\""

let entity_format value =
  let fields = fields value "ENTITY_FORMAT" [ "assignment"; "separator"; "labels" ] in
  List.iter
    (fun key ->
      let value = required value.span key fields in
      let text = text_value value in
      if text = "" || String.contains text '/' || String.contains text '\\' then
        require value "entity separators must be nonempty text within one path component")
    [ "assignment"; "separator" ];
  optional "labels"
    (fun v ->
      let fields = record_value v in
      let labels =
        List.map
          (fun ((key : string located), value) -> { key with value = text_value value })
          fields
      in
      unique labels)
    fields

let expression value =
  let pending = Stack.create () in
  Stack.push (value, 0) pending;
  while not (Stack.is_empty pending) do
    let (value : expr), depth = Stack.pop pending in
    if depth > max_nesting then require value "expression nesting exceeds 128";
    let push value = Stack.push (value, depth + 1) pending in
    let args values =
      arguments values;
      List.iter (fun (a : argument) -> push a.value) values
    in
    match value.node with
    | Call (callee, values) ->
        push callee;
        args values
    | Parameters values -> args values
    | Signature (values, output) ->
        args values;
        push output
    | Select (base, fields) ->
        push base;
        unique (List.map fst fields);
        List.iter (fun (_, v) -> push v) fields
    | Record fields ->
        unique (List.map fst fields);
        List.iter (fun (_, v) -> push v) fields
    | List values -> List.iter push values
    | Remove v | Group v | Unary (_, v) -> push v
    | Binary (_, a, b) ->
        push a;
        push b
    | Name _ | Variable _ | Number _ | String _ | Boolean _ -> ()
  done

let entry_value (entry : entry) =
  match entry.value with Some value -> value | None -> fail entry.span "missing value"

let children allowed entry =
  List.iter
    (fun child ->
      if child.names <> [] || not (List.mem child.keyword.value allowed) then
        fail child.span ("unknown child `" ^ child.keyword.value ^ "`"))
    entry.children;
  unique (List.map (fun child -> child.keyword) entry.children)

let no_children entry = children [] entry

let no_names entry =
  if entry.names <> [] then fail entry.span "this entry takes no declaration name"

let one_name entry =
  match entry.names with
  | [ name ] -> name.value
  | _ -> fail entry.span "expected one declaration name"

let ports value args =
  List.iter
    (fun (arg : argument) ->
      if arg.key = None then require arg.value "signature ports must be named";
      descriptor `Input arg.value)
    args;
  arguments args;
  ignore value

let implementation entry output =
  let implementations =
    List.filter
      (fun child -> List.mem child.keyword.value [ "command"; "calculate"; "steps" ])
      entry.children
  in
  let view = match output.node with Call ({ node = Name "VIEW"; _ }, _) -> true | _ -> false in
  if (view && implementations <> []) || ((not view) && List.length implementations <> 1) then
    fail entry.span
      "an operation needs exactly one of command, calculate or steps; a VIEW needs none"

let artifact_child entry =
  no_names entry;
  no_children entry;
  let value = entry_value entry in
  match entry.keyword.value with
  | "path" -> path value
  | "type" -> type_value value
  | "dims" -> each_name value
  | "review" -> ( match value.node with Boolean true -> () | _ -> each_name value)
  | "check" | "screen" | "flag" -> gates value
  | _ -> fail entry.span "unknown artifact setting"

let default_setting entry =
  no_names entry;
  no_children entry;
  if entry.shell <> None then fail entry.span "a shell body belongs to its operation"
  else
    let value = entry_value entry in
    match entry.keyword.value with
    | "path" -> path value
    | "ext" -> extension value
    | "entities" -> entity_format value
    | "check" | "screen" | "review" | "flag" -> gates value
    | "uses" -> tools value
    | "anchored" -> ignore (bool_value value)
    | "cores" -> if integer value < 1 then require value "cores is a positive whole number"
    | "memory" -> ignore (text_value value)
    | _ -> fail entry.span "this setting cannot be a default"

let rec pipeline context entry =
  let keyword = entry.keyword.value in
  if entry.default then (
    no_names entry;
    no_children entry;
    default_setting entry)
  else if keyword = "default" then (
    no_names entry;
    List.iter (fun child -> default_setting child) entry.children)
  else if
    entry.names = [] && entry.value = None && List.mem keyword [ "source"; "product"; "operation" ]
  then List.iter (pipeline context) entry.children
  else
    match keyword with
    | "stage" ->
        ignore (one_name entry);
        if entry.value <> None then fail entry.span "a stage takes children, not a value";
        List.iter
          (fun child ->
            if
              (not (List.mem child.keyword.value [ "stage"; "product"; "default" ]))
              && not child.default
            then fail child.span "this declaration belongs at file level";
            pipeline `Stage child)
          entry.children
    | "source" ->
        ignore (one_name entry);
        descriptor `Source (entry_value entry);
        children [ "path" ] entry;
        List.iter artifact_child entry.children
    | "product" ->
        if entry.names = [] then fail entry.span "a product needs a name";
        unique entry.names;
        let callee, args = call (entry_value entry) in
        if String.uppercase_ascii callee = callee then
          fail entry.span "a product calls a user operation";
        List.iter (fun (a : argument) -> selection a.value) args;
        children [ "path"; "type"; "dims"; "check"; "screen"; "review"; "flag"; "outputs" ] entry;
        List.iter
          (fun child ->
            if child.keyword.value = "outputs" then (
              unique (List.map (fun c -> c.keyword) child.children);
              List.iter
                (fun output ->
                  if
                    not
                      (List.exists
                         (fun (name : string located) -> name.value = output.keyword.value)
                         entry.names)
                  then fail output.span "unknown bound output";
                  children [ "path"; "type"; "dims"; "check"; "screen"; "review"; "flag" ] output;
                  List.iter artifact_child output.children)
                child.children)
            else artifact_child child)
          entry.children
    | "operation" ->
        if context <> `File then fail entry.span "operations are declared at file level";
        ignore (one_name entry);
        let value = entry_value entry in
        (match value.node with
        | Signature (args, output) ->
            ports value args;
            (match output.node with
            | Parameters outputs ->
                List.iter
                  (fun (a : argument) ->
                    if a.key = None then require a.value "outputs must be named";
                    descriptor `Output a.value)
                  outputs
            | _ -> descriptor `Output output);
            children
              [ "command"; "calculate"; "steps"; "verify"; "cores"; "memory"; "uses"; "anchored" ]
              entry;
            implementation entry output
        | _ -> require value "expected an operation signature");
        List.iter
          (fun child ->
            match child.keyword.value with
            | "command" | "verify" ->
                if child.shell = None then fail child.span "expected shell text"
            | "steps" ->
                List.iter
                  (fun step ->
                    if step.keyword.value <> "product" then
                      fail step.span "steps contain products only";
                    pipeline `Steps step)
                  child.children
            | "calculate" -> numeric (entry_value child)
            | "uses" -> tools (entry_value child)
            | "anchored" -> ignore (bool_value (entry_value child))
            | "cores" ->
                if integer (entry_value child) < 1 then
                  require (entry_value child) "cores is a positive whole number"
            | "memory" -> ignore (text_value (entry_value child))
            | _ -> ())
          entry.children
    | "check" | "screen" ->
        ignore (one_name entry);
        (match entry.value with
        | None -> ()
        | Some { node = Group value; _ } -> ignore (name_value value)
        | Some { node = Parameters args; _ } ->
            List.iter
              (fun (a : argument) ->
                if a.key <> None then require a.value "gate parameters are names";
                ignore (name_value a.value))
              args
        | Some value -> require value "gate parameters use parentheses");
        children [ "command" ] entry;
        if entry.children = [] then fail entry.span "a check or screen needs a command"
    | "review" | "flag" ->
        no_names entry;
        no_children entry;
        ignore (name_value (entry_value entry))
    | "use" ->
        if List.length entry.names > 1 then fail entry.span "an import has at most one alias";
        ignore (text_value (entry_value entry));
        children [ "names" ] entry;
        List.iter (fun child -> each_name (entry_value child)) entry.children
    | "type" ->
        no_names entry;
        no_children entry;
        type_value (entry_value entry)
    | "types" ->
        no_names entry;
        no_children entry;
        if not (List.mem (text_value (entry_value entry)) [ "standard"; "strict" ]) then
          fail entry.span "types is standard or strict"
    | "root" | "output" ->
        no_names entry;
        no_children entry;
        ignore (text_value (entry_value entry))
    | "dimensions" ->
        no_names entry;
        no_children entry;
        each_name (entry_value entry)
    | "tool" ->
        no_names entry;
        no_children entry;
        ignore (name_value (entry_value entry))
    | _ -> fail entry.keyword.span ("unknown declaration `" ^ keyword ^ "`")

let recipe entry =
  let keyword = entry.keyword.value in
  match keyword with
  | "pipeline" | "root" | "output" | "tools" ->
      no_names entry;
      no_children entry;
      ignore (text_value (entry_value entry))
  | "inputs" ->
      no_names entry;
      unique (List.map (fun child -> child.keyword) entry.children);
      List.iter
        (fun child ->
          no_names child;
          no_children child;
          ignore (text_value (entry_value child)))
        entry.children
  | "review" | "flag" ->
      ignore (one_name entry);
      no_children entry;
      ignore (text_value (entry_value entry))
  | "exclude" | "require" | "prefer" -> (
      no_names entry;
      children [ "reason" ] entry;
      List.iter (fun child -> ignore (text_value (entry_value child))) entry.children;
      let value = entry_value entry in
      match value.node with
      | Call ({ node = Name "GROUP"; _ }, _) ->
          let fields = fields value "GROUP" [ "values" ] in
          List.iter (fun (_, v) -> literal v) (record_value (required value.span "values" fields))
      | Call ({ node = Name "GROUPS"; _ }, _) ->
          let fields = fields value "GROUPS" [ "dims"; "when" ] in
          each_name (required value.span "dims" fields);
          condition (required value.span "when" fields)
      | String _ when keyword = "prefer" -> ()
      | _ when keyword = "prefer" ->
          require value "prefer takes a quoted glob, such as \"*/calibration.txt\""
      | _ when keyword = "require" -> require value "require takes GROUPS(...)"
      | _ -> selection value)
  | _ -> fail entry.span ("unknown recipe entry `" ^ keyword ^ "`")

let environment entry =
  if entry.keyword.value <> "tools" then fail entry.span "expected tools: block";
  no_names entry;
  unique (List.map (fun e -> e.keyword) entry.children);
  List.iter
    (fun child ->
      no_names child;
      no_children child;
      let value = entry_value child in
      match value.node with
      | Call ({ node = Name "IDENTITY"; _ }, _) ->
          let fields = fields value "IDENTITY" [ "value" ] in
          ignore (text_value (required value.span "value" fields))
      | Call ({ node = Name "PROBE"; _ }, _) ->
          let fields = fields value "PROBE" [ "args" ] in
          let args = required value.span "args" fields in
          each_text args;
          if list_value args = [] then require args "a probe needs a program"
      | _ -> require value "expected IDENTITY(...) or PROBE(...)")
    entry.children

let default_diagnostics entries =
  let seen = Hashtbl.create 16 and diagnostics = ref [] in
  let rec scope path entries =
    List.iter
      (fun (entry : entry) ->
        if entry.default then
          let key = String.concat "/" (path @ [ entry.keyword.value ]) in
          match Hashtbl.find_opt seen key with
          | Some first -> (
              try duplicate entry.keyword.span first ("default " ^ entry.keyword.value)
              with Invalid d -> diagnostics := d :: !diagnostics)
          | None -> Hashtbl.add seen key entry.keyword.span
        else if entry.keyword.value = "default" then
          scope path (List.map (fun e -> { e with default = true }) entry.children)
        else if entry.keyword.value = "stage" then
          scope (path @ List.map (fun (n : string located) -> n.value) entry.names) entry.children)
      entries
  in
  scope [] entries;
  List.rev !diagnostics

let validate kind document =
  let diagnostics =
    ref (document.diagnostics @ if kind = Pipeline then default_diagnostics document.entries else [])
  in
  let singletons = Hashtbl.create 8 in
  let rec values entry =
    Option.iter expression entry.value;
    List.iter values entry.children
  in
  List.iter
    (fun entry ->
      try
        values entry;
        let key = entry.keyword.value in
        let singleton_key =
          if (key = "review" || key = "flag") && kind = Recipe then key ^ " " ^ one_name entry
          else key
        in
        (if
           ((key = "review" || key = "flag") && kind = Recipe)
           || List.mem key
                (match kind with
                | Pipeline -> [ "types"; "root"; "output"; "dimensions" ]
                | Recipe -> [ "pipeline"; "root"; "output"; "tools"; "inputs" ]
                | Environment -> [ "tools" ])
         then
           let key = singleton_key in
           match Hashtbl.find_opt singletons key with
           | Some first -> duplicate entry.keyword.span first key
           | None -> Hashtbl.add singletons key entry.keyword.span);
        match kind with
        | Pipeline -> pipeline `File entry
        | Recipe -> recipe entry
        | Environment -> environment entry
      with Invalid diagnostic -> diagnostics := diagnostic :: !diagnostics)
    document.entries;
  {
    document with
    diagnostics =
      List.stable_sort
        (fun (a : diagnostic) (b : diagnostic) -> Int.compare a.span.start b.span.start)
        !diagnostics;
  }
