
(** Heterogeneous typed keys.

    The previous implementation used a global mutable registry. That is not
    Domain-safe. We instead make the key self-contained: it carries a default
    value and a printer. *)

type 'a key = {
  id : 'a Type.Id.t;
  default : 'a;
  to_string : 'a -> string;
}

let add (type a) (default : a) (to_string : a -> string) : a key =
  { id = Type.Id.make (); default; to_string }

let default (type a) (k : a key) : a =
  k.default

let to_string (type a) (k : a key) (v : a) : string =
  k.to_string v

let id (type a) (k : a key) : a Type.Id.t =
  k.id

let unit_key : unit key = add () (fun () -> "()")
let int_key : int key = add 0 string_of_int
let string_key : string key = add "" (fun x -> x)
let bool_key : bool key = add false string_of_bool
let float_key : float key = add 0.0 string_of_float






