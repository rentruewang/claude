(* GitHub PR style view of a `git diff`, with diff2html. Split or unified, with a switch.
   Files can expand, up to the entire file.
   Opens the browser if interactive, else prints the html.

   Usage:
     pr_diff.exe diff <base> <head>
     pr_diff.exe commit <rev>
     pr_diff.exe patch <title> <patch>

   Base, head and rev are anything git knows: branch, tag, commit.
   Prefer `diff` and `commit`, as they can always expand.
   `patch` only can inside the repo, for files whose hash (`index` line) git has. *)

open Cmdliner

(* `full` has the entire file as context, if git has it. *)
type file = { diff : string; full : string option }

(* `base` is what the diff applies on, if known. *)
type source = { title : string; base : string; files : file list }

let try_git ?stderr args =
  let git = Unix.open_process_in (Filename.quote_command "git" args ?stderr) in
  let out = In_channel.input_all git in
  match Unix.close_process_in git with
  | Unix.WEXITED 0 -> Some (Text.unix_newlines out)
  | _ -> None

let git args = match try_git args with Some out -> out | None -> exit 1
let git_line args = String.trim (git args)

(* 1 diff per file. Text before the first one stays with it. *)
let split_files text =
  let header = Str.regexp "^diff --git " in
  let next from =
    try Str.search_forward header text from
    with Not_found -> String.length text
  in
  let rec split start from =
    let stop = next from in
    let file = String.sub text start (stop - start) in
    if stop = String.length text then [ file ] else file :: split stop (stop + 1)
  in
  if text = "" then [] else split 0 (next 0 + 1 |> min (String.length text))

let context lines = "-U" ^ string_of_int lines
let entire = context 1_000_000

let from_git ~title ~base command rev : source =
  let diffs lines = git (command @ [ lines; rev; "--" ]) |> split_files in
  let file diff full = { diff; full = Some full } in
  { title; base; files = List.map2 file (diffs (context 3)) (diffs entire) }

(* 3 dots: changes in head since it forked from base, like GitHub. *)
let from_diff base head : source =
  let title = base ^ "..." ^ head in
  let fork = git_line [ "merge-base"; base; head ] in
  let hash = git_line [ "rev-parse"; "--short"; fork ] in
  from_git ~title ~base:(base ^ " (" ^ hash ^ ")") [ "diff" ] title

let from_commit rev =
  (* Tags can point to a commit, but `git show` prints the tag itself. *)
  let rev = rev ^ "^{commit}" in
  let log format = git_line [ "show"; "-s"; "--format=" ^ format; rev; "--" ] in
  (* Merges have many parents, compare to the first. The first commit has none. *)
  let base = List.hd (String.split_on_char ' ' (log "%p")) in
  from_git ~title:(log "%h %s") ~base
    [ "show"; "--format="; "--first-parent" ]
    rev

let trailer = Str.regexp "^-- ?\nend of patch[ \t\n]*"

(* Drop the trailer from pbpaste_check, only if it ends the file. *)
let read_patch path =
  let text = Text.read path in
  let len = String.length text in
  match Str.search_backward trailer text len with
  | start when Str.match_end () = len -> String.sub text 0 start
  | _ | (exception Not_found) -> text

(* Find the old file by its hash, like `git am -3`, apply the patch, then diff again.
   Uses its own index, so the repo's index and files stay the same. *)
let expand diff =
  let ( let* ) = Option.bind in
  let patch = Filename.temp_file "pr-diff" ".patch" in
  let index = Filename.temp_file "pr-diff" ".index" in
  let git = try_git ~stderr:Filename.null in
  Fun.protect ~finally:(fun () ->
      [ patch; index; index ^ ".lock" ]
      |> List.filter Sys.file_exists
      |> List.iter Sys.remove)
  @@ fun () ->
  Text.write patch diff;
  let* _ = git [ "apply"; "--build-fake-ancestor=" ^ index; patch ] in
  Unix.putenv "GIT_INDEX_FILE" index;
  let* old = git [ "write-tree" ] in
  let* _ = git [ "apply"; "--cached"; patch ] in
  git [ "diff"; "--cached"; entire; String.trim old; "--" ]

let from_patch title path =
  let diffs = split_files (read_patch path) in
  (* `git apply` ignores files outside of the current folder. *)
  try_git ~stderr:Filename.null [ "rev-parse"; "--show-toplevel" ]
  |> Option.iter (fun root -> Sys.chdir (String.trim root));
  {
    title;
    base = "";
    files = List.map (fun diff -> { diff; full = expand diff }) diffs;
  }

(* `&` goes first, or it would escape the others again. *)
let escape_html text =
  [
    ("&", "&amp;");
    ("<", "&lt;");
    (">", "&gt;");
    ("\"", "&quot;");
    ("'", "&#x27;");
  ]
  |> List.fold_left (fun text (sub, by) -> Text.replace ~sub ~by text) text

(* `</` is escaped so that the diff cannot close the script tag. *)
let render { title; base; files } =
  let text text = `String text in
  let file { diff; full } =
    `Assoc
      [ ("diff", text diff); ("full", Option.fold ~none:`Null ~some:text full) ]
  in
  let fill name by =
    Str.substitute_first (Str.regexp_string name) (fun _ -> by)
  in
  let json value =
    Yojson.Basic.to_string value |> Text.replace ~sub:"</" ~by:"<\\/"
  in
  (* From the last one, as the filled text can have the names too. *)
  Template.html
  |> fill "__FILES__" (json (`List (List.map file files)))
  |> fill "__BASE__" (json (text base))
  |> fill "__H1__" (escape_html title)
  |> fill "__TITLE__" (escape_html title)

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
let show browser source =
  let page = render source in
  let opened = (browser || Unix.isatty Unix.stdout) && open_browser page in
  if not opened then print_endline page

let browser =
  Arg.(value & flag & info [ "browser" ] ~doc:"Open the browser even if piped.")

let arg index name =
  Arg.(required & pos index (some string) None & info [] ~docv:name)

let diff_command =
  Cmd.v
    (Cmd.info "diff" ~doc:"Compare two branches, tags or commits.")
    Term.(
      const show $ browser $ (const from_diff $ arg 0 "BASE" $ arg 1 "HEAD"))

let commit_command =
  Cmd.v
    (Cmd.info "commit" ~doc:"Show a commit.")
    Term.(const show $ browser $ (const from_commit $ arg 0 "REV"))

let patch_command =
  Cmd.v
    (Cmd.info "patch"
       ~doc:"Show a patch file. Prefer the others, as they can always expand.")
    Term.(
      const show $ browser $ (const from_patch $ arg 0 "TITLE" $ arg 1 "PATCH"))

let () =
  Cmd.group (Cmd.info "pr_diff") [ diff_command; commit_command; patch_command ]
  |> Cmd.eval |> exit
