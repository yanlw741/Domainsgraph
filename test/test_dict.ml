let dict() = 
  let key = Domainsgraph.Dict.int_key in
  let v = Domainsgraph.Dict.default key in
  print_endline (Domainsgraph.Dict.to_string key v);
  print_endline "Hello, World!"

let () = dict()
