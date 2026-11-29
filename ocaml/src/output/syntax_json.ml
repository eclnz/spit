open Ast
open Json

let diagnostic source (d : diagnostic) =
  let line, column = Source.position source d.span.start in
  Object
    [
      ("start", Number d.span.start);
      ("finish", Number d.span.finish);
      ("line", Number line);
      ("column", Number column);
      ("message", str (Diagnostics.render_problem d.problem));
    ]
