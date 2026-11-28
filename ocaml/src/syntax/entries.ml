open Ast
open Span
open Syntax_tree

type physical = { span : span; indent : int; content : int }

let physical source =
  let length = String.length source in
  let pending = ref [] and start = ref 0 in
  while !start < length do
    let finish = Option.value (String.index_from_opt source !start '\n') ~default:length in
    let content = ref !start in
    while !content < finish && source.[!content] = ' ' do
      incr content
    done;
    let span = { source; start = !start; finish } in
    pending := { span; indent = !content - !start; content = !content } :: !pending;
    start := finish + 1
  done;
  Array.of_list (List.rev !pending)

let ignored line =
  let content = trim { line.span with start = line.content } in
  empty content || starts "#" content

let header_end lines index =
  let first = lines.(index) in
  let source = first.span.source in
  let stack = ref [] and quoted = ref false and escaped = ref false in
  let current = ref index and complete = ref false and last = ref first.span.finish in
  while (not !complete) && !current < Array.length lines do
    let line = lines.(!current) in
    let declaration =
      let raw = text (trim line.span) in
      List.exists
        (fun prefix -> String.starts_with ~prefix raw)
        [ "source "; "product "; "operation "; "stage "; "default "; "check "; "screen "; "use " ]
    in
    if !current > index && !stack <> [] && line.indent <= first.indent && declaration then
      fail first.span "unclosed value before next declaration";
    let cursor = ref (if !current = index then first.content else line.content) in
    while !cursor < line.span.finish do
      let c = source.[!cursor] in
      (if !quoted then (
         if !escaped then escaped := false
         else if c = '\\' then escaped := true
         else if c = '"' then quoted := false)
       else
         match c with
         | '"' -> quoted := true
         | '#' -> cursor := line.span.finish
         | '(' -> stack := ')' :: !stack
         | '[' -> stack := ']' :: !stack
         | '{' -> stack := '}' :: !stack
         | ')' | ']' | '}' -> (
             match !stack with
             | closing :: rest when c = closing -> stack := rest
             | _ -> fail (slice !cursor (!cursor + 1) line.span) "mismatched closing delimiter")
         | _ -> ());
      incr cursor
    done;
    if !quoted then fail line.span "strings cannot contain literal newlines";
    last := line.span.finish;
    if !stack = [] then complete := true else incr current
  done;
  if not !complete then fail first.span "unclosed delimiter";
  (!last, !current + 1)

let shell lines index after inline =
  let first = lines.(index) in
  if not (empty inline) then ({ span = inline; indent = 0; payload = text inline }, after)
  else
    let finish = ref after and indent = ref max_int in
    while
      !finish < Array.length lines
      && (empty (trim lines.(!finish).span) || lines.(!finish).indent > first.indent)
    do
      let line = lines.(!finish) in
      if not (empty (trim line.span)) then indent := min !indent line.indent;
      incr finish
    done;
    if !indent = max_int then fail first.span "shell body is empty";
    let buffer = Buffer.create 128 in
    for at = after to !finish - 1 do
      let line = lines.(at) in
      let start = min line.span.finish (line.span.start + !indent) in
      Buffer.add_substring buffer line.span.source start (line.span.finish - start);
      if line.span.finish < String.length line.span.source then Buffer.add_char buffer '\n'
    done;
    let start = if after < !finish then lines.(after).span.start else first.span.finish in
    let ending = if !finish > after then lines.(!finish - 1).span.finish else start in
    ( { span = slice start ending first.span; indent = !indent; payload = Buffer.contents buffer },
      !finish )

let header ?group lines index =
  let line = lines.(index) in
  if line.content < line.span.finish && line.span.source.[line.content] = '\t' then
    fail line.span "tabs are not allowed in structural indentation";
  let state = Lexer.create { line.span with start = line.content } in
  let first = Lexer.identifier state in
  let default = first.value = "default" && (Lexer.peek state).kind <> Lexer.Symbol ":" in
  let keyword = if default then Lexer.identifier state else first in
  let names = ref [] in
  let default = default || group = Some "default" in
  let keyword =
    match group with
    | Some "default" -> keyword
    | Some group ->
        names := [ keyword ];
        { keyword with value = group }
    | None -> keyword
  in
  while (Lexer.peek state).kind <> Lexer.Symbol ":" do
    if !names <> [] then Lexer.expect state ",";
    names := Lexer.identifier state :: !names
  done;
  Lexer.expect state ":";
  let value_start = state.cursor in
  if List.mem keyword.value [ "command"; "verify" ] then
    let value = horizontal (slice value_start line.span.finish line.span) in
    let shell, after = shell lines index (index + 1) value in
    ( {
        span = line.span;
        keyword;
        names = List.rev !names;
        default;
        value = None;
        shell = Some shell;
        children = [];
      },
      after )
  else
    let finish, after = header_end lines index in
    let input = slice value_start finish line.span in
    let reader = Lexer.create input in
    let value =
      match (Lexer.peek reader).kind with
      | End -> None
      | _ -> Some (Expression.parse ~signature:(keyword.value = "operation" && !names <> []) input)
    in
    ( {
        span = slice line.content finish line.span;
        keyword;
        names = List.rev !names;
        default;
        value;
        shell = None;
        children = [];
      },
      after )

let parse source =
  let lines = physical source in
  let diagnostics = ref [] in
  let rec scope depth expected group index =
    if depth > max_nesting then fail lines.(index).span "entry nesting exceeds 128";
    let cursor = ref index and entries = ref [] in
    while
      !cursor < Array.length lines && (ignored lines.(!cursor) || lines.(!cursor).indent >= expected)
    do
      let at = !cursor in
      let line = lines.(at) in
      if ignored line then incr cursor
      else if line.indent > expected then (
        diagnostics :=
          { span = line.span; problem = Syntax_error "unexpected indentation" } :: !diagnostics;
        incr cursor)
      else
        try
          let entry, after = header ?group lines at in
          let next = ref after in
          while !next < Array.length lines && ignored lines.(!next) do
            incr next
          done;
          let children, finish =
            if entry.shell = None && !next < Array.length lines && lines.(!next).indent > expected
            then
              let group =
                if
                  entry.value = None && entry.names = []
                  && List.mem entry.keyword.value [ "source"; "product"; "operation"; "default" ]
                then Some entry.keyword.value
                else None
              in
              scope (depth + 1) lines.(!next).indent group !next
            else ([], after)
          in
          entries := { entry with children } :: !entries;
          cursor := finish
        with Invalid diagnostic ->
          diagnostics := diagnostic :: !diagnostics;
          cursor := at + 1;
          while
            !cursor < Array.length lines
            && (ignored lines.(!cursor)
               || lines.(!cursor).indent > expected
               ||
               let line = lines.(!cursor) in
               line.content < line.span.finish
               && String.contains ")] }" line.span.source.[line.content])
          do
            incr cursor
          done
    done;
    (List.rev !entries, !cursor)
  in
  let entries, _ = scope 0 0 None 0 in
  { entries; diagnostics = List.rev !diagnostics }
