(** Typed errors raised by the library.

    The library historically raised a mix of [Failure], [Invalid_argument], and
    other exceptions. This module provides a stable, typed surface so callers
    can reliably handle failures.
*)

type t =
  | Key_not_registered
  | Type_mismatch
  | Not_an_element
  | Not_a_group
  | Different_graphs
  | Invalid_precedence
  | Concurrent_write
  | Pool_torn_down
  | Pool_active
  | Invalid_num_domains

exception E of t

val to_string : t -> string

