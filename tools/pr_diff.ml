(* GitHub PR style view of a `git diff`, with diff2html. Split if the viewport is wider than tall, else unified.
   Opens the browser if interactive, else prints the html.

   Usage:
     pr_diff.exe patch <title> <patch>
     pr_diff.exe diff <base> <head> *)

open Cmdliner

let trailer = Str.regexp "^-- ?\nend of patch[ \t\n]*"

(* Drop the trailer from pbpaste_check, only if it ends the file. *)
let patch_diff path =
  let text = Text.read path in
  let len = String.length text in
  match Str.search_backward trailer text len with
  | start when Str.match_end () = len -> String.sub text 0 start
  | _ | (exception Not_found) -> text

let branch_diff spec =
  let git =
    Unix.open_process_in (Filename.quote_command "git" [ "diff"; spec; "--" ])
  in
  let diff = In_channel.input_all git in
  match Unix.close_process_in git with
  | Unix.WEXITED 0 -> Text.unix_newlines diff
  | _ -> exit 1

(* `&` goes first, or it would escape the others again. *)
let escape_html text =
  [ ("&", "&amp;"); ("<", "&lt;"); (">", "&gt;"); ("\"", "&quot;"); ("'", "&#x27;") ]
  |> List.fold_left (fun text (sub, by) -> Text.replace ~sub ~by text) text

(* `</` is escaped so that the diff cannot close the script tag. *)
let render title diff =
  let json =
    Yojson.Basic.to_string (`String diff) |> Text.replace ~sub:"</" ~by:"<\\/"
  in
  Template.html
  |> Text.replace ~sub:"__TITLE__" ~by:(escape_html title)
  |> Str.substitute_first (Str.regexp_string "__DIFF__") (fun _ -> json)

(* Linux has `xdg-open`, macOS has `open`. *)
let open_browser page =
  (* Not deleted, as the browser reads it after we exit. *)
  let path = Filename.temp_file "pr-diff" ".html" in
  Text.write path page;
  let opens command =
    Filename.quote_command command [ path ] ~stdout:Filename.null
      ~stderr:Filename.null
    |> Sys.command = 0
  in
  List.exists opens [ "xdg-open"; "open" ]

(* Print if there is no browser. *)
let show browser page =
  let opened = (browser || Unix.isatty Unix.stdout) && open_browser page in
  if not opened then print_endline page

let show_patch browser title path = show browser (render title (patch_diff path))

(* 3 dots: changes in head since it forked from base, like GitHub. *)
let show_diff browser base head =
  let spec = base ^ "..." ^ head in
  show browser (render spec (branch_diff spec))

let browser =
  Arg.(value & flag & info [ "browser" ] ~doc:"Open the browser even if piped.")

let arg index name =
  Arg.(required & pos index (some string) None & info [] ~docv:name)

let patch_command =
  Cmd.v
    (Cmd.info "patch" ~doc:"Show a patch file.")
    Term.(const show_patch $ browser $ arg 0 "TITLE" $ arg 1 "PATCH")

let diff_command =
  Cmd.v
    (Cmd.info "diff" ~doc:"Compare two branches.")
    Term.(const show_diff $ browser $ arg 0 "BASE" $ arg 1 "HEAD")

let () =
  Cmd.group (Cmd.info "pr_diff") [ patch_command; diff_command ]
  |> Cmd.eval |> exit
