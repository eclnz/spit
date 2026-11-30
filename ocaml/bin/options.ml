type command = Check_command | Dag_command

type t =
  | Help of command option
  | Version
  | Check of string
  | Dag of string * string * string option
  | Recipe of string * string option
  | Pipeline of string * string option * string option * string option

type mistake = { message : string; command : command option }

let usage = function
  | None -> "usage: spit COMMAND [ARGUMENTS]"
  | Some Check_command -> "usage: spit check PIPELINE"
  | Some Dag_command ->
      "usage: spit dag RECIPE.spitin [-o FILE]\n\
      \       spit dag PIPELINE.spit [--root DIR] [--output-root DIR] [-o FILE]\n\
      \       spit dag PIPELINE INVENTORY [-o FILE]"

let description = function
  | None ->
      "  spit check PIPELINE      check a pipeline and its imports, without reading data\n\
      \  spit dag RECIPE.spitin   resolve a dataset's jobs and print the DAG as JSON\n\
      \  spit --version, -V       print the version\n\
      \  spit --help, -h          print this help\n\n\
       `spit COMMAND --help` describes a command."
  | Some Check_command ->
      "Check PIPELINE, a .spit file, and the libraries it imports, without reading data.\n\
       Prints `checked PIPELINE` when they are valid. A recipe is checked when `spit dag`\n\
       resolves it."
  | Some Dag_command ->
      "Discover a dataset's inputs, resolve every job, and print the DAG as JSON.\n\n\
      \  -o, --output FILE    write the DAG to FILE instead of standard output\n\
      \  --root DIR           the dataset's root, for a pipeline that names none\n\
      \  --output-root DIR    where a pipeline's outputs go"

let help command = usage command ^ "\n\n" ^ description command

let more = function
  | None -> "Run `spit --help` for the commands."
  | Some Check_command -> "Run `spit check --help` for more."
  | Some Dag_command -> "Run `spit dag --help` for its options."

let distance left right =
  let columns = String.length right + 1 in
  let previous = Array.init columns Fun.id in
  String.iteri
    (fun row character ->
      let diagonal = ref previous.(0) in
      previous.(0) <- row + 1;
      for column = 1 to columns - 1 do
        let above = previous.(column) in
        let cost = if character = right.[column - 1] then 0 else 1 in
        previous.(column) <- min (min (above + 1) (previous.(column - 1) + 1)) (!diagonal + cost);
        diagonal := above
      done)
    left;
  previous.(columns - 1)

let suggestion word candidates =
  let close = List.filter (fun candidate -> distance word candidate <= 2) candidates in
  match close with [] -> "" | candidate :: _ -> Printf.sprintf "; did you mean `%s`?" candidate

let mistake ?command message = Error { message; command }

let is_option argument = String.length argument > 1 && argument.[0] = '-'

let wants_help arguments =
  List.exists (fun argument -> argument = "--help" || argument = "-h") arguments

let check = function
  | [] -> mistake ~command:Check_command "`check` needs a PIPELINE"
  | [ path ] when Filename.check_suffix path ".spitin" ->
      mistake ~command:Check_command
        (Printf.sprintf
           "`%s` is a recipe; `spit check` takes its pipeline, and `spit dag %s` checks the recipe"
           path path)
  | [ path ] when not (is_option path) -> Ok (Check path)
  | arguments -> (
      match List.find_opt is_option arguments with
      | Some option ->
          mistake ~command:Check_command (Printf.sprintf "`check` takes no option `%s`" option)
      | None ->
          mistake ~command:Check_command
            (Printf.sprintf "`check` takes one PIPELINE; found %d files" (List.length arguments)))

type dag_arguments = {
  files : string list;
  output : string option;
  root : string option;
  output_root : string option;
}

let dag_options = [ "-o"; "--output"; "--root"; "--output-root" ]

let rec dag_arguments found = function
  | [] -> Ok { found with files = List.rev found.files }
  | "--json" :: _ -> mistake ~command:Dag_command "`dag` always prints JSON; leave out `--json`"
  | option :: rest when List.mem option dag_options -> (
      let value = match option with "-o" | "--output" -> "a FILE" | _ -> "a DIR" in
      match rest with
      | [] -> mistake ~command:Dag_command (Printf.sprintf "`%s` needs %s" option value)
      | path :: rest -> (
          let given = function
            | Some _ -> mistake ~command:Dag_command (Printf.sprintf "`%s` is given twice" option)
            | None -> Ok ()
          in
          match option with
          | "-o" | "--output" ->
              Result.bind (given found.output) (fun () ->
                  dag_arguments { found with output = Some path } rest)
          | "--root" ->
              Result.bind (given found.root) (fun () ->
                  dag_arguments { found with root = Some path } rest)
          | _ ->
              Result.bind (given found.output_root) (fun () ->
                  dag_arguments { found with output_root = Some path } rest)))
  | option :: _ when is_option option ->
      mistake ~command:Dag_command
        (Printf.sprintf "unknown option `%s` for `dag`%s" option (suggestion option dag_options))
  | file :: rest -> dag_arguments { found with files = file :: found.files } rest

let dag arguments =
  Result.bind
    (dag_arguments { files = []; output = None; root = None; output_root = None } arguments)
    (fun { files; output; root; output_root } ->
      let directories = root <> None || output_root <> None in
      match files with
      | [] -> mistake ~command:Dag_command "`dag` needs a RECIPE.spitin or a PIPELINE.spit"
      | [ recipe ] when Filename.check_suffix recipe ".spitin" ->
          if directories then
            mistake ~command:Dag_command
              "a recipe names its own root and output; `--root` and `--output-root` are for a \
               .spit pipeline"
          else Ok (Recipe (recipe, output))
      | [ pipeline ] when Filename.check_suffix pipeline ".spit" ->
          Ok (Pipeline (pipeline, root, output_root, output))
      | [ file ] ->
          mistake ~command:Dag_command
            (Printf.sprintf "`dag` takes a RECIPE.spitin or a PIPELINE.spit, not `%s`" file)
      | [ pipeline; inventory ] ->
          if directories then
            mistake ~command:Dag_command
              "an INVENTORY names its own root; `--root` and `--output-root` are for a .spit \
               pipeline resolved alone"
          else Ok (Dag (pipeline, inventory, output))
      | _ ->
          mistake ~command:Dag_command
            (Printf.sprintf "`dag` takes a file, or a PIPELINE and its INVENTORY; found %d files"
               (List.length files)))

let parse = function
  | [ "--help" ] | [ "-h" ] -> Ok (Help None)
  | [ "--version" ] | [ "-V" ] -> Ok Version
  | [] -> mistake "name a command"
  | "check" :: arguments when wants_help arguments -> Ok (Help (Some Check_command))
  | "check" :: arguments -> check arguments
  | "dag" :: arguments when wants_help arguments -> Ok (Help (Some Dag_command))
  | "dag" :: arguments -> dag arguments
  | word :: _ when is_option word ->
      mistake
        (Printf.sprintf "unknown option `%s`%s" word (suggestion word [ "--help"; "--version" ]))
  | word :: _ ->
      mistake (Printf.sprintf "unknown command `%s`%s" word (suggestion word [ "check"; "dag" ]))
