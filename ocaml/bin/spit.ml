open Data

let run options =
  match options with
  | Options.Help command -> Ok (Options.help command, None)
  | Options.Version -> Ok ("spit " ^ Version.value, None)
  | Options.Check path ->
      let+ _ = Driver.check path in
      ("checked " ^ path, None)
  | Options.Pipeline (path, root, output_root, output) ->
      let+ dag = Driver.pipeline path root output_root in
      (Json.to_string dag, output)
  | Options.Recipe (path, output) ->
      let+ dag = Driver.recipe path in
      (Json.to_string dag, output)
  | Options.Dag (pipeline, inventory, output) ->
      let+ dag = Driver.dag pipeline inventory in
      (Json.to_string dag, output)

let write (text, output) =
  match output with
  | None | Some "-" -> print_endline text
  | Some path ->
      let channel = open_out_bin path in
      Fun.protect
        ~finally:(fun () -> close_out channel)
        (fun () -> output_string channel (text ^ "\n"))

let shown path =
  let prefix = Sys.getcwd () ^ "/" in
  if String.starts_with ~prefix path then
    String.sub path (String.length prefix) (String.length path - String.length prefix)
  else path

let render (e : Data.error) =
  let subject, message = Problem.parts e.problem in
  let e = { e with file = Option.map shown e.file } in
  let subject = shown subject in
  let location =
    match (e.file, e.span) with
    | None, None -> ""
    | Some file, None -> file ^ ": "
    | file, Some span ->
        let line, column = Source.position (Source.index span.source) span.start in
        Printf.sprintf "%s%d:%d: "
          (Option.fold ~none:"" ~some:(fun file -> file ^ ":") file)
          line column
  in
  location ^ if Some subject = e.file then message else subject ^ ": " ^ message

let mistaken ({ message; command } : Options.mistake) =
  prerr_endline ("spit: " ^ message);
  prerr_endline (Options.usage command);
  prerr_endline (Options.more command);
  exit 2

let () =
  let options =
    match Options.parse (List.tl (Array.to_list Sys.argv)) with
    | Ok options -> options
    | Error mistake -> mistaken mistake
  in
  let result =
    try
      let* output = run options in
      write output;
      Ok ()
    with
    | Sys_error message -> one (error (Problem.File_failed message))
    | Unix.Unix_error (code, operation, path) ->
        one (error (Problem.File_failed (operation ^ " " ^ path ^ ": " ^ Unix.error_message code)))
  in
  match result with
  | Ok () -> ()
  | Error errors ->
      List.iter (fun error -> prerr_endline (render error)) errors;
      exit 2
