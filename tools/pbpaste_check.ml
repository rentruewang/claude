(* Mimic `copy in browser -> pbpaste | git apply`, auto fix with a trailer.
   Usage: pbpaste_check.exe <patch>. Prints PASS, FIXED (rewritten in place) or FAIL: <git error>. *)

let trailer = "-- \nend of patch\n"

(* What a clipboard copy can do: nbsp -> space, strip trailing whitespace, drop final newline(s). *)
let mangle text =
  text
  |> Text.replace ~sub:"\u{a0}" ~by:" "
  |> String.split_on_char '\n'
  |> List.map (fun line -> Text.rstrip line)
  |> String.concat "\n"
  |> Text.rstrip

(* `Error` has git's message for the pasted text, `Ok ()` if it parses. *)
let check text =
  let ((out, input, err) as git) =
    Unix.open_process_full "git apply --numstat" (Unix.environment ())
  in
  output_string input (mangle text);
  close_out input;
  let _ = In_channel.input_all out in
  let message = In_channel.input_all err in
  match Unix.close_process_full git with
  | Unix.WEXITED 0 -> Ok ()
  | _ -> Error (String.trim message)

let run path =
  let text = Text.read path in
  (* Only newlines, as a last line of " " is an empty context line. *)
  let fixed = Text.rstrip ~chars:"\n" text ^ "\n" ^ trailer in
  match check text with
  | Ok () -> print_endline "PASS"
  | Error _ -> (
      match check fixed with
      | Ok () ->
          Text.write path fixed;
          print_endline "FIXED"
      | Error message ->
          print_endline ("FAIL: " ^ message);
          exit 1)

let () =
  match Sys.argv with
  | [| _; path |] -> run path
  | _ ->
      prerr_endline ("usage: " ^ Sys.argv.(0) ^ " <patch>");
      exit 1
