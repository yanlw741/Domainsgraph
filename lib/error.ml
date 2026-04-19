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

let to_string = function
  | Key_not_registered -> "key not registered"
  | Type_mismatch -> "type mismatch"
  | Not_an_element -> "expected an element task"
  | Not_a_group -> "expected a group task"
  | Different_graphs -> "tasks belong to different graphs"
  | Invalid_precedence -> "invalid precedence relationship"
  | Concurrent_write -> "concurrent modification during write"
  | Pool_torn_down -> "pool already torn down"
  | Pool_active -> "tasks are active on pool"
  | Invalid_num_domains -> "num_domains must be at least 0"

