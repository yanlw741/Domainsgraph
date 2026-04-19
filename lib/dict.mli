type 'a key
(** A typed key describing values of type ['a].

    A key carries:
    - a unique type identifier (for runtime type equality checks),
    - a default value (used to initialize task promises),
    - and a [to_string] function (used for visualization/debug).

    Register keys before parallel runs if your program relies on the global
    registry; treat keys as part of the static setup of a graph. *)

val unit_key : unit key
val int_key : int key
val string_key : string key
val bool_key : bool key
val float_key : float key

(** Create a fresh key. *)
val add : 'a -> ('a -> string) -> 'a key

(** Return the default value carried by the key. *)
val default : 'a key -> 'a

(** Pretty-print a value using the key's printer. *)
val to_string : 'a key -> 'a -> string

(** Expose the underlying identifier (for Graph's meta equality). *)
val id : 'a key -> 'a Type.Id.t