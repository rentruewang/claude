(* Replace every `sub` literally. `Str.global_replace` would interpret backslashes in `by`. *)
let replace ~sub ~by text =
  Str.global_substitute (Str.regexp_string sub) (fun _ -> by) text

(* CRLF, CR -> LF. *)
let unix_newlines text =
  text |> replace ~sub:"\r\n" ~by:"\n" |> replace ~sub:"\r" ~by:"\n"

let read path =
  In_channel.with_open_bin path In_channel.input_all |> unix_newlines

let write path text =
  Out_channel.with_open_bin path (fun file ->
      Out_channel.output_string file text)

let rec rstrip ?(chars = " \t\n\r\011\012") text =
  let last = String.length text - 1 in
  if last >= 0 && String.contains chars text.[last] then
    rstrip ~chars (String.sub text 0 last)
  else text
