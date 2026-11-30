open Ast
open Syntax_tree

let lift = function Ok v -> v | Error d -> raise (Invalid d)

let reference (value : expr) =
  let raw = Schema.name_value value in
  match String.split_on_char '.' raw with
  | [ name ] -> { namespace = None; name }
  | [ namespace; name ] -> { namespace = Some namespace; name }
  | _ -> fail value.span "references have at most one namespace"

let synthetic text = { source = text; start = 0; finish = String.length text }

let rec typ (value : expr) =
  match value.node with
  | Variable name -> Var name
  | Name _ -> Named (reference value, [])
  | Call (callee, args) ->
      Named (reference callee, List.map (fun (a : argument) -> typ a.value) args)
  | _ -> fail value.span "expected a type"

let literal (value : expr) =
  match value.node with
  | String text | Number text -> text
  | Unary ("-", { node = Number text; _ }) -> "-" ^ text
  | _ -> Schema.require value "expected literal text or number"

let names value = List.map Schema.name_value (Schema.list_value value)

let rec descriptor (value : expr) =
  match value.node with
  | Name "IDENTITIES" -> (None, Identities, [])
  | _ -> called_descriptor value

and called_descriptor value =
  let name, args = Schema.call value in
  let parameters =
    match name with
    | "FILE" -> [ "type"; "ext"; "dims"; "under"; "check"; "screen"; "review"; "flag" ]
    | "FOLDER" -> [ "type"; "dims"; "seed"; "check"; "screen"; "review"; "flag" ]
    | "VIEW" -> [ "type" ]
    | _ -> fail value.span "expected an artifact description"
  in
  let fields = Schema.bind value.span parameters args in
  let typ = Option.map typ (List.assoc_opt "type" fields) in
  let shape =
    match name with
    | "FILE" ->
        File
          (Option.map
             (fun (v : expr) ->
               match v.node with
               | List (first :: _) -> Replace (Schema.text_value first)
               | _ -> Replace (Schema.text_value v))
             (List.assoc_opt "ext" fields))
    | "FOLDER" -> (
        match List.assoc_opt "seed" fields with
        | Some v -> Folder_from (Schema.name_value v)
        | None -> Folder)
    | _ -> View
  in
  (typ, shape, fields)

let gate value =
  let negated, value = match value.node with Remove v -> (true, v) | _ -> (false, value) in
  let callee, args =
    match value.node with Call (callee, args) -> (callee, args) | _ -> (value, [])
  in
  {
    gate = reference callee;
    negated;
    args = List.map (fun (a : argument) -> literal a.value) args;
    arg_keys =
      List.map
        (fun (a : argument) -> Option.map (fun (key : string located) -> key.value) a.key)
        args;
  }

let gate_kind = function
  | "check" -> Gate_kind.Check
  | "screen" -> Screen
  | "flag" -> Flag
  | _ -> Review

let gates target fields =
  List.filter_map
    (fun key ->
      Option.map
        (fun (v : expr) ->
          {
            span = v.span;
            value = Setting.Gate (gate_kind key, target, List.map gate (Schema.list_value v));
          })
        (List.assoc_opt key fields))
    [ "check"; "screen"; "review"; "flag" ]

let script (entry : entry) =
  match entry.shell with
  | None -> fail entry.span "expected a shell body"
  | Some shell -> lift (Template.script ~indent:shell.indent shell.span)

let string_pattern (value : expr) text =
  let parsed =
    match Pattern.path (synthetic text) with
    | Ok parsed -> parsed
    | Error diagnostic -> raise (Invalid { diagnostic with span = value.span })
  in
  let rec relocate = function
    | Pattern_text text -> Pattern_text { text with span = value.span }
    | Pattern_value part -> Pattern_value { part with span = value.span }
    | Pattern_optional parts -> Pattern_optional (List.map relocate parts)
  in
  { parsed with span = value.span; segments = List.map relocate parsed.segments }

let parts (value : expr) =
  match value.node with
  | String text -> (string_pattern value text).segments
  | _ -> fail value.span "a path rule is a quoted template"

let pattern (value : expr) = { span = value.span; segments = parts value; suffix = None }

let extensions (fields : (string * expr) list) =
  match List.assoc_opt "ext" fields with
  | Some { node = List values; _ } -> List.map Schema.text_value values
  | Some value -> [ Schema.text_value value ]
  | None -> []

let entity_settings value =
  let fields = Schema.fields value "ENTITY_FORMAT" [ "assignment"; "separator"; "labels" ] in
  let assignment = Schema.text_value (Schema.required value.span "assignment" fields) in
  let separator = Schema.text_value (Schema.required value.span "separator" fields) in
  let part value_ = Pattern_value { span = value.span; value = value_ } in
  let pattern =
    {
      span = value.span;
      suffix = None;
      segments =
        [
          part Entity_key; Pattern_text { span = value.span; value = assignment }; part Entity_value;
        ];
    }
  in
  let format =
    Setting.Entities (Every_dimension, Format { span = value.span; pattern; separator })
  in
  let labels =
    match List.assoc_opt "labels" fields with
    | None -> []
    | Some record ->
        List.map
          (fun ((key : string located), v) ->
            Setting.Entities (Named_dimension key.value, Rename (Schema.text_value v)))
          (Schema.record_value record)
  in
  List.map (fun value_ -> { span = value.span; value = value_ }) (format :: labels)

let rec calculation (value : expr) =
  match value.node with
  | Number text | Name text -> text
  | Group v -> "(" ^ calculation v ^ ")"
  | Unary (op, v) -> op ^ "(" ^ calculation v ^ ")"
  | Binary (op, a, b) -> "(" ^ calculation a ^ " " ^ op ^ " " ^ calculation b ^ ")"
  | Call ({ node = Name name; _ }, args) ->
      let values =
        List.concat_map
          (fun (a : argument) ->
            match a.value.node with
            | List values -> List.map calculation values
            | _ -> [ calculation a.value ])
          args
      in
      String.lowercase_ascii name ^ "(" ^ String.concat ", " values ^ ")"
  | _ -> fail value.span "expected a calculation"

let setting operation artifact (entry : entry) =
  let wrap value = [ { span = entry.span; value } ] in
  match entry.keyword.value with
  | "command" -> wrap (Setting.Command (operation, script entry))
  | "verify" -> wrap (Setting.Verify (operation, script entry))
  | "path" -> wrap (Setting.Path (artifact, pattern (Schema.entry_value entry)))
  | "ext" -> wrap (Setting.Ext (artifact, Replace (Schema.text_value (Schema.entry_value entry))))
  | "entities" -> entity_settings (Schema.entry_value entry)
  | "review" when match artifact with Named_artifact _ -> true | _ -> false ->
      let name =
        match artifact with
        | Named_artifact name -> name
        | _ -> invalid_arg "a product review targets a named artifact"
      in
      let value = Schema.entry_value entry in
      let evidence =
        match value.node with
        | Boolean true -> []
        | _ -> List.map Schema.name_value (Schema.list_value value)
      in
      wrap (Setting.Product_review (name, evidence))
  | ("check" | "screen" | "review" | "flag") as key ->
      wrap
        (Setting.Gate
           (gate_kind key, artifact, List.map gate (Schema.list_value (Schema.entry_value entry))))
  | "uses" ->
      let used value =
        match value.node with
        | Remove v -> { tool = Schema.name_value v; used = false }
        | _ -> { tool = Schema.name_value value; used = true }
      in
      wrap (Setting.Uses (operation, List.map used (Schema.list_value (Schema.entry_value entry))))
  | "calculate" ->
      let value = Schema.entry_value entry in
      wrap (Setting.Calculate (operation, { span = value.span; value = calculation value }))
  | "anchored" -> wrap (Setting.Anchored (operation, Schema.bool_value (Schema.entry_value entry)))
  | ("cores" | "memory") as key ->
      wrap (Setting.Resources (operation, [ (key, literal (Schema.entry_value entry)) ]))
  | _ -> []

let rec selection key (value : expr) =
  match value.node with
  | Call ({ node = Name "IDENTITIES"; _ }, args) ->
      let fields = Schema.bind value.span [ "of"; "status" ] args in
      let fate =
        match List.assoc_opt "status" fields with
        | None -> None
        | Some status -> (
            match Schema.name_value status with
            | "kept" -> Some Kept
            | "dropped" -> Some Dropped
            | _ -> fail status.span "an identity port's status is `kept` or `dropped`")
      in
      let inner = selection key (Schema.required value.span "of" fields) in
      { inner with span = value.span; identities = Some fate }
  | _ -> plain_selection key value

and plain_selection key (value : expr) =
  let artifact, fields =
    match value.node with
    | Name _ -> (value, [])
    | Select (base, fields) -> (base, fields)
    | _ -> fail value.span "expected an artifact selection"
  in
  let iteration ((name : string located), config) =
    let it =
      match name.value with
      | "where" ->
          Where
            (List.map
               (fun ((key : string located), value) -> (key.value, literal value))
               (Schema.record_value config))
      | "vary" -> Vary (names config)
      | "each" -> Each (names config)
      | "same" -> Same (names config)
      | "first" -> First (Schema.name_value config)
      | "last" -> Last (Schema.name_value config)
      | _ -> fail name.span "unknown selection key"
    in
    { span = value.span; value = it }
  in
  let rank (i : iteration located) = match i.value with Where _ -> 0 | _ -> 1 in
  {
    span = value.span;
    artifact_span = artifact.span;
    key;
    artifact = reference artifact;
    iterations =
      List.stable_sort (fun a b -> Int.compare (rank a) (rank b)) (List.map iteration fields);
    identities = None;
  }

let binding (entry : entry) =
  let value = Schema.entry_value entry in
  let callee, args =
    match value.node with
    | Call (callee, args) -> (callee, args)
    | _ -> fail value.span "expected a call"
  in
  let args = List.map (fun (a : argument) -> selection a.key a.value) args in
  let declared =
    let find key = List.find_opt (fun c -> c.keyword.value = key) entry.children in
    match (find "type", find "dims") with
    | None, None -> None
    | typ_, dims ->
        Some
          {
            typ = Option.map (fun c -> typ (Schema.entry_value c)) typ_;
            dims = Option.map (fun c -> names (Schema.entry_value c)) dims;
          }
  in
  {
    span = entry.span;
    names = List.map (fun (n : string located) -> n.value) entry.names;
    name_spans = List.map (fun (n : string located) -> n.span) entry.names;
    call = { span = value.span; callee_span = callee.span; callee = reference callee; args };
    declared;
    review =
      Option.map
        (fun child ->
          let value = Schema.entry_value child in
          match value.node with
          | Boolean true -> []
          | _ -> List.map Schema.name_value (Schema.list_value value))
        (List.find_opt (fun child -> child.keyword.value = "review") entry.children);
  }

let param (arg : argument) =
  let key =
    match arg.key with Some key -> key | None -> fail arg.value.span "expected a named port"
  in
  let many, value, constraints =
    match arg.value.node with
    | Call ({ node = Name "MANY"; _ }, args) -> (
        let fields = Schema.bind arg.value.span [ "description"; "min" ] args in
        ( true,
          Schema.required arg.value.span "description" fields,
          match List.assoc_opt "min" fields with Some v -> [ Min (Schema.integer v) ] | None -> []
        ))
    | _ -> (false, arg.value, [])
  in
  let typ, representation, fields = descriptor value in
  ( {
      span = arg.value.span;
      name = key.value;
      many = many || representation = Identities;
      representation;
      extensions = extensions fields;
      typ;
      constraints;
    },
    fields )

let operation (entry : entry) =
  let name = Schema.one_name entry in
  let args, output =
    match (Schema.entry_value entry).node with
    | Signature (args, output) -> (args, output)
    | _ -> fail entry.span "expected signature"
  in
  let params = List.map param args in
  let outputs =
    match output.node with Parameters args -> args | _ -> [ { key = None; value = output } ]
  in
  let outputs =
    List.map
      (fun (a : argument) ->
        let typ, shape, fields = descriptor a.value in
        ( {
            span = a.value.span;
            name = Option.map (fun (k : string located) -> k.value) a.key;
            typ;
            shape;
          },
          fields ))
      outputs
  in
  let body =
    Option.map
      (fun child -> List.map binding child.children)
      (List.find_opt (fun c -> c.keyword.value = "steps") entry.children)
  in
  let declaration : operation_decl =
    { span = entry.span; name; params = List.map fst params; outputs = List.map fst outputs; body }
  in
  let settings = List.concat_map (setting (Named_operation name) Every_artifact) entry.children in
  let resources, settings =
    List.partition
      (fun (s : Setting.t located) -> match s.value with Setting.Resources _ -> true | _ -> false)
      settings
  in
  let settings =
    match resources with
    | [] -> settings
    | first :: _ ->
        {
          first with
          value =
            Setting.Resources
              ( Named_operation name,
                List.concat_map
                  (fun (s : Setting.t located) ->
                    match s.value with Setting.Resources (_, values) -> values | _ -> [])
                  resources );
        }
        :: settings
  in
  let settings =
    settings
    @ List.concat_map (fun ((p : param), fields) -> gates (Input_of (name, p.name)) fields) params
    @ List.concat_map
        (fun ((o : output), fields) -> gates (Output_of (name, o.name)) fields)
        outputs
  in
  (declaration, settings)

let empty_pipeline =
  {
    types = None;
    root = None;
    output_dir = None;
    imports = [];
    type_defs = [];
    dimensions = [];
    tools = [];
    gates = [];
    global = Scope.empty;
  }

let lower document =
  let diagnostics = ref document.diagnostics in
  let invalid entry =
    List.exists
      (fun (d : diagnostic) ->
        d.span.start >= entry.span.start && d.span.start <= entry.span.finish)
      document.diagnostics
  in
  let rec scope entries =
    let pipeline = ref empty_pipeline and job = ref 0 in
    let rec add entry =
      if not (invalid entry) then
        try
          let p = !pipeline in
          let global = p.global in
          let key = entry.keyword.value in
          if entry.default then
            pipeline :=
              {
                p with
                global =
                  {
                    global with
                    settings =
                      List.rev_append (setting Every_operation Every_artifact entry) global.settings;
                  };
              }
          else if key = "default" then
            List.iter (fun child -> add { child with default = true }) entry.children
          else if
            entry.names = [] && entry.value = None
            && List.mem key [ "source"; "operation"; "product" ]
          then List.iter add entry.children
          else
            match key with
            | "types" ->
                pipeline :=
                  {
                    p with
                    types =
                      Some
                        (if Schema.text_value (Schema.entry_value entry) = "strict" then Strict
                         else Standard);
                  }
            | "root" ->
                pipeline := { p with root = Some (Schema.text_value (Schema.entry_value entry)) }
            | "output" ->
                pipeline :=
                  { p with output_dir = Some (Schema.text_value (Schema.entry_value entry)) }
            | "dimensions" -> pipeline := { p with dimensions = names (Schema.entry_value entry) }
            | "tool" ->
                pipeline :=
                  { p with tools = Schema.name_value (Schema.entry_value entry) :: p.tools }
            | "use" ->
                let selected = List.find_opt (fun c -> c.keyword.value = "names") entry.children in
                let import =
                  {
                    span = entry.span;
                    from = Schema.text_value (Schema.entry_value entry);
                    alias = (match entry.names with [ name ] -> Some name.value | _ -> None);
                    names = Option.map (fun c -> names (Schema.entry_value c)) selected;
                  }
                in
                pipeline := { p with imports = import :: p.imports }
            | "type" ->
                let value = Schema.entry_value entry in
                let callee, args =
                  match value.node with Call (callee, args) -> (callee, args) | _ -> (value, [])
                in
                let params =
                  List.map
                    (fun (a : argument) ->
                      match a.value.node with
                      | Variable name -> name
                      | _ -> fail a.value.span "type parameters must be variables")
                    args
                in
                pipeline :=
                  {
                    p with
                    type_defs =
                      { span = entry.span; name = Schema.name_value callee; params } :: p.type_defs;
                  }
            | "source" ->
                let name = Schema.one_name entry in
                let typ, shape, fields = descriptor (Schema.entry_value entry) in
                let placement =
                  match (List.assoc_opt "under" fields, List.assoc_opt "dims" fields) with
                  | Some _, _ -> Here
                  | _, Some value -> Dims (names value)
                  | _ -> Dims []
                in
                let artifact =
                  {
                    span = (List.hd entry.names).span;
                    name;
                    origin = Found { typ; shape; placement };
                  }
                in
                let settings =
                  gates (Named_artifact name) fields
                  @ List.concat_map (setting Every_operation (Named_artifact name)) entry.children
                in
                pipeline :=
                  {
                    p with
                    global =
                      {
                        global with
                        artifacts = artifact :: global.artifacts;
                        settings = List.rev_append settings global.settings;
                      };
                  }
            | "product" ->
                let bound = binding entry in
                let global = Scope.prepend_binding !job global bound in
                incr job;
                let settings =
                  List.concat_map
                    (fun name ->
                      List.concat_map (setting Every_operation (Named_artifact name)) entry.children)
                    bound.names
                in
                let individual =
                  List.concat_map
                    (fun c ->
                      if c.keyword.value <> "outputs" then []
                      else
                        List.concat_map
                          (fun output ->
                            List.concat_map
                              (setting Every_operation (Named_artifact output.keyword.value))
                              output.children)
                          c.children)
                    entry.children
                in
                pipeline :=
                  {
                    p with
                    global =
                      {
                        global with
                        settings = List.rev_append (settings @ individual) global.settings;
                      };
                  }
            | "operation" ->
                let declaration, settings = operation entry in
                pipeline :=
                  {
                    p with
                    global =
                      {
                        global with
                        operations = declaration :: global.operations;
                        settings = List.rev_append settings global.settings;
                      };
                  }
            | "stage" ->
                let child = scope entry.children in
                pipeline :=
                  {
                    p with
                    global =
                      {
                        global with
                        stages =
                          { name = Schema.one_name entry; scope = child.global } :: global.stages;
                      };
                  }
            | "review" ->
                pipeline :=
                  {
                    p with
                    gates = Review (Schema.name_value (Schema.entry_value entry)) :: p.gates;
                  }
            | "flag" ->
                pipeline :=
                  {
                    p with
                    gates = Flag (Schema.name_value (Schema.entry_value entry)) :: p.gates;
                  }
            | "check" | "screen" ->
                let name = Schema.one_name entry in
                let params =
                  match entry.value with
                  | None -> []
                  | Some { node = Group value; _ } -> [ Schema.name_value value ]
                  | Some { node = Parameters args; _ } ->
                      List.map (fun (a : argument) -> Schema.name_value a.value) args
                  | _ -> []
                in
                let command = List.find (fun c -> c.keyword.value = "command") entry.children in
                let test = { name; params; script = script command } in
                pipeline :=
                  { p with gates = (if key = "check" then Check test else Screen test) :: p.gates }
            | _ -> ()
        with Invalid diagnostic -> diagnostics := diagnostic :: !diagnostics
    in
    List.iter add entries;
    let p = !pipeline in
    {
      p with
      imports = List.rev p.imports;
      type_defs = List.rev p.type_defs;
      tools = List.rev p.tools;
      gates = List.rev p.gates;
      global = Scope.finish_reversed p.global;
    }
  in
  let pipeline = scope document.entries in
  ( pipeline,
    List.stable_sort (fun (a : diagnostic) b -> Int.compare a.span.start b.span.start) !diagnostics
  )
