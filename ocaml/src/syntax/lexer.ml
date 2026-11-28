open Ast
open Span
open Syntax_tree

type kind = Ident of string | Text of string | Numeric of string | Symbol of string | End

type token = { span : span; kind : kind }

type t = { input : span; mutable cursor : int; mutable cached : token option }

let create input = { input; cursor = input.start; cached = None }

let location state first = slice first state.cursor state.input

let error state first message = fail (location state first) message

let rec trivia state =
  let source = state.input.source in
  while state.cursor < state.input.finish && whitespace source.[state.cursor] do
    state.cursor <- state.cursor + 1
  done;
  if state.cursor < state.input.finish && source.[state.cursor] = '#' then (
    while state.cursor < state.input.finish && source.[state.cursor] <> '\n' do
      state.cursor <- state.cursor + 1
    done;
    trivia state)

let hex = function
  | '0' .. '9' as c -> Char.code c - Char.code '0'
  | 'a' .. 'f' as c -> Char.code c - Char.code 'a' + 10
  | 'A' .. 'F' as c -> Char.code c - Char.code 'A' + 10
  | _ -> -1

let codepoint state first =
  let value = ref 0 in
  for _ = 1 to 4 do
    if state.cursor >= state.input.finish then error state first "incomplete Unicode escape";
    let digit = hex state.input.source.[state.cursor] in
    if digit < 0 then error state first "invalid Unicode escape";
    value := (!value * 16) + digit;
    state.cursor <- state.cursor + 1
  done;
  !value

let utf8 buffer value =
  let byte n = Buffer.add_char buffer (Char.chr n) in
  if value < 0x80 then byte value
  else if value < 0x800 then (
    byte (0xc0 lor (value lsr 6));
    byte (0x80 lor (value land 0x3f)))
  else if value < 0x10000 then (
    byte (0xe0 lor (value lsr 12));
    byte (0x80 lor ((value lsr 6) land 0x3f));
    byte (0x80 lor (value land 0x3f)))
  else (
    byte (0xf0 lor (value lsr 18));
    byte (0x80 lor ((value lsr 12) land 0x3f));
    byte (0x80 lor ((value lsr 6) land 0x3f));
    byte (0x80 lor (value land 0x3f)))

let string state first =
  let buffer = Buffer.create 32 in
  let finished = ref false in
  state.cursor <- state.cursor + 1;
  while (not !finished) && state.cursor < state.input.finish do
    let c = state.input.source.[state.cursor] in
    state.cursor <- state.cursor + 1;
    match c with
    | '"' -> finished := true
    | '\\' -> (
        if state.cursor = state.input.finish then error state first "unclosed string";
        let escaped = state.input.source.[state.cursor] in
        state.cursor <- state.cursor + 1;
        match escaped with
        | '"' | '\\' | '/' -> Buffer.add_char buffer escaped
        | 'b' -> Buffer.add_char buffer '\b'
        | 'f' -> Buffer.add_char buffer '\012'
        | 'n' -> Buffer.add_char buffer '\n'
        | 'r' -> Buffer.add_char buffer '\r'
        | 't' -> Buffer.add_char buffer '\t'
        | 'u' ->
            let high = codepoint state first in
            let value =
              if high >= 0xd800 && high <= 0xdbff then (
                if not (starts_at "\\u" state.cursor state.input) then
                  error state first "high surrogate needs a low surrogate";
                state.cursor <- state.cursor + 2;
                let low = codepoint state first in
                if low < 0xdc00 || low > 0xdfff then error state first "invalid low surrogate";
                0x10000 + ((high - 0xd800) lsl 10) + low - 0xdc00)
              else if high >= 0xdc00 && high <= 0xdfff then
                error state first "unexpected low surrogate"
              else high
            in
            utf8 buffer value
        | _ -> error state first "invalid JSON string escape")
    | c when Char.code c < 0x20 -> error state first "unescaped control character in string"
    | c -> Buffer.add_char buffer c
  done;
  if not !finished then error state first "unclosed string";
  Text (Buffer.contents buffer)

let number state first =
  let source = state.input.source in
  let digit () =
    state.cursor < state.input.finish
    && source.[state.cursor] >= '0'
    && source.[state.cursor] <= '9'
  in
  let digits () =
    let start = state.cursor in
    while digit () do
      state.cursor <- state.cursor + 1
    done;
    if state.cursor = start then error state first "expected a digit"
  in
  if source.[state.cursor] = '0' then (
    state.cursor <- state.cursor + 1;
    if digit () then error state first "quote text with leading zeros")
  else digits ();
  if state.cursor < state.input.finish && source.[state.cursor] = '.' then (
    state.cursor <- state.cursor + 1;
    digits ());
  if state.cursor < state.input.finish && List.mem source.[state.cursor] [ 'e'; 'E' ] then (
    state.cursor <- state.cursor + 1;
    if state.cursor < state.input.finish && List.mem source.[state.cursor] [ '+'; '-' ] then
      state.cursor <- state.cursor + 1;
    digits ());
  Numeric (text (location state first))

let scan state =
  trivia state;
  let first = state.cursor in
  let kind =
    if first = state.input.finish then End
    else
      let c = state.input.source.[first] in
      if c = '"' then string state first
      else if c >= '0' && c <= '9' then number state first
      else if letter c || c = '_' then (
        state.cursor <- state.cursor + 1;
        while state.cursor < state.input.finish && name_char state.input.source.[state.cursor] do
          state.cursor <- state.cursor + 1
        done;
        Ident (text (location state first)))
      else (
        state.cursor <- state.cursor + 1;
        let two =
          List.find_opt
            (fun symbol -> starts_at symbol first state.input)
            [ "->"; "=="; "!="; "<="; ">=" ]
        in
        match two with
        | Some symbol ->
            state.cursor <- first + 2;
            Symbol symbol
        | None when String.contains "()[]{},:.$!+-*/<>" c -> Symbol (String.make 1 c)
        | None -> error state first ("unexpected character " ^ String.make 1 c))
  in
  { span = location state first; kind }

let peek state =
  match state.cached with
  | Some token -> token
  | None ->
      let token = scan state in
      state.cached <- Some token;
      token

let take state =
  let token = peek state in
  state.cached <- None;
  token

let accept state symbol =
  match (peek state).kind with
  | Symbol found when found = symbol ->
      ignore (take state);
      true
  | _ -> false

let expect state symbol =
  if not (accept state symbol) then fail (peek state).span ("expected `" ^ symbol ^ "`")

let identifier state =
  match take state with
  | { kind = Ident value; span } -> { Ast.span; value }
  | token -> fail token.span "expected a name"

let finish state =
  match (peek state).kind with
  | End -> ()
  | _ -> fail (peek state).span "unexpected text after value"
