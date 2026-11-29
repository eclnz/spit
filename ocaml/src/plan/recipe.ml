open Ast
open Data
include Recipe_syntax

let source checked name =
  match Hashtbl.find_opt checked.names name with
  | Some id when Array.mem id checked.sources -> Ok (id, product checked id)
  | _ -> error (Problem.Recipe_names_no_source name)

let attach_path (product : product) (pattern : pattern) =
  let specific (setting : Setting.t located) =
    match setting.value with
    | Setting.Path (Named_artifact name, _) -> name = product.name
    | _ -> false
  in
  if List.exists specific product.settings then error (Problem.Recipe_path_twice product.name)
  else
    let setting =
      { span = pattern.span; value = Setting.Path (Named_artifact product.name, pattern) }
    in
    Ok { product with settings = product.settings @ [ setting ] }

let apply_default checked (pattern : pattern option) =
  match pattern with
  | None -> checked
  | Some pattern ->
      let products =
        Array.map
          (fun (product : product) ->
            let own =
              List.exists
                (fun (setting : Setting.t located) ->
                  match setting.value with
                  | Setting.Path (Named_artifact name, _) -> name = product.name
                  | _ -> false)
                product.settings
            in
            if Array.mem product.id checked.sources && not own then
              {
                product with
                settings =
                  product.settings
                  @ [
                      {
                        span = pattern.span;
                        value = Setting.Path (Named_artifact product.name, pattern);
                      };
                    ];
              }
            else product)
          checked.products
      in
      { checked with products }

let apply_paths checked paths =
  let* overrides =
    read_list
      (fun (name, pattern) ->
        let* id, product = source checked name in
        let+ product = attach_path product pattern in
        (id, product))
      paths
  in
  let products = Array.copy checked.products in
  List.iter (fun (id, product) -> products.(Product_id.index id) <- product) overrides;
  Ok { checked with products }
