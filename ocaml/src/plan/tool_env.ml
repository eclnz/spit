open Ast
open Data

type tool = { name : string; identity : string option; probe : string list option }

let parse text =
  let document = Parser.document ~kind:Schema.Environment text in
  match document.diagnostics with
  | diagnostic :: _ -> Inventory.syntax "tools" (Error diagnostic)
  | [] -> (
      try
        let tools =
          List.concat_map
            (fun (entry : Syntax_tree.entry) ->
              List.map
                (fun (child : Syntax_tree.entry) ->
                  let value = Schema.entry_value child in
                  match value.node with
                  | Syntax_tree.Call ({ node = Name "IDENTITY"; _ }, _) ->
                      let fields = Schema.fields value "IDENTITY" [ "value" ] in
                      {
                        name = child.keyword.value;
                        identity =
                          Some (Schema.text_value (Schema.required value.span "value" fields));
                        probe = None;
                      }
                  | _ ->
                      let fields = Schema.fields value "PROBE" [ "args" ] in
                      let args = Schema.required value.span "args" fields in
                      {
                        name = child.keyword.value;
                        identity = None;
                        probe = Some (List.map Schema.text_value (Schema.list_value args));
                      })
                entry.children)
            document.entries
        in
        Ok tools
      with Syntax_tree.Invalid diagnostic -> Inventory.syntax "tools" (Error diagnostic))

let json tool =
  Json.Object
    [
      ("name", Json.Text tool.name);
      ("identity", Json.option Json.str tool.identity);
      ("probe", Json.option Json.strings tool.probe);
    ]

let used declared operation settings =
  List.fold_left
    (fun tools (setting : Setting.t located) ->
      match setting.value with
      | Uses (target, uses) when target = Every_operation || target = Named_operation operation ->
          List.fold_left
            (fun tools used ->
              if used.used && List.mem used.tool declared && not (List.mem used.tool tools) then
                tools @ [ used.tool ]
              else if not used.used then List.filter (( <> ) used.tool) tools
              else tools)
            tools uses
      | _ -> tools)
    [] settings

let validate declared tools =
  let names = List.map (fun tool -> tool.name) tools in
  match List.find_opt (fun name -> not (List.mem name names)) declared with
  | Some name -> error (Problem.Tool_without_identity name)
  | None -> Ok ()
