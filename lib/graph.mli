(** Build and inspect a task dependency graph.

    A graph contains tasks (nodes) connected by precedence constraints (edges).
    The graph is executed by {!Pool}.
*)

type t
(** A graph instance. *)

type task
(** A task handle within a graph. Opaque: internal fields are not exposed. *)

type execute_state = Ready | Done | Incoming | Stale | Fresh

(** A typed result payload attached to a task. *)
type meta = M : 'a Dict.key * 'a -> meta

module Element : sig
  type t
end

module Group : sig
  type t
end

type behavior = Execute | Decision | Branch | Member

(** {2 Construction} *)

val create_graph : ?name:string -> unit -> t

val tasks : t -> task list
(** Return the current list of tasks registered in the graph. *)

val add_task :
  graph:t ->
  name:string ->
  key:'a Dict.key ->
  deps:task list ->
  ?partincr:bool ->
  func:(unit -> 'a) ->
  unit ->
  task
(** Register an executable task that returns ['a] and stores [M (key, result)]
    as this task's metadata for downstream {!read} / {!write} and
    for incremental {!Pool.run} comparisons.

    [~partincr] (default [false]) marks the task as participating in partial
    incremental updates when it sits inside a group created with
    [~partincr:true]. *)

val depends_on : task:task -> on:task -> unit
(** [depends_on ~task ~on:pred] records that [task] must run after [pred].

    Raises {!Error.E} [Different_graphs] if the tasks belong to different graphs,
    or [Invalid_precedence] if the relationship is not permitted. *)

val declare_task : graph:t -> name:string -> ?partincr:bool -> unit -> task
(** Declare a task whose function can be supplied later via {!configure_task}. *)

val configure_task : task:task -> key:'a Dict.key -> (unit -> 'a) -> unit

val mark_ready : task:task -> unit

(** {2 Groups} *)

val add_group :
  graph:t ->
  name:string ->
  members:task list ->
  deps:task list ->
  ?partincr:bool ->
  unit ->
  task
(** A group clusters member tasks: the group completes when its internal
    subgraph completes. [~partincr:true] enables incremental rescoping when new
    members are added later via {!add_group_members} (see examples). *)

val add_group_members : group:task -> tasks:task list -> unit

val flip_group_edges : group:task -> unit

(** {2 Branch / loop} *)

val add_branch :
  graph:t ->
  name:string ->
  deps:task list ->
  on_false:task ->
  on_true:task ->
  (unit -> bool) ->
  task
(** [add_branch ~deps ~on_false ~on_true cond] registers a decision task.

    - When [cond ()] is [false], the scheduler runs [on_false].
    - When [cond ()] is [true], the scheduler runs [on_true].

    The branch targets are marked internally so the pool can treat them as
    branch nodes. *)

val add_loop :
  graph:t ->
  name:string ->
  yes:task ->
  no:task ->
  (unit -> bool) ->
  task
(** A loop is a specialized decision:

    - When the condition returns [true], it schedules [yes] and the [yes] task
      is wired to eventually re-check the condition again.
    - When the condition returns [false], it schedules [no] and the loop exits.

    Typical iteration uses {!read} / {!write} on a numeric {!Dict.key} owned by
    an upstream task; the loop example under the examples directory mirrors this
    pattern. *)

(** {2 Results} *)

val read : task:task -> key:'a Dict.key -> 'a
val write : task:task -> value:'a -> key:'a Dict.key -> unit

(** {2 Debug / visualization} *)

val to_dot : graph:t -> string
val to_dot_with_state : graph:t -> string

(** {2 Internal (used by Pool)} *)

val get_name : task -> string
val get_state : task -> execute_state
val set_state : task -> execute_state -> unit
val get_task_meta : task -> meta option
val get_element_meta : Element.t -> meta option
val equal_meta : meta option -> meta option -> bool

val task_behavior : task -> behavior
val task_set_behavior : task -> behavior -> unit
val task_partincr : task -> bool

val task_dependents : task -> task list
val task_successors : task -> task list

val task_unfinished_get : task -> int
val task_unfinished_set : task -> int -> unit
val task_unfinished_fetch_and_add : task -> int -> int
val task_unfinished_incr : task -> unit

val task_view : task -> [ `Element of Element.t | `Group of Group.t ]

val element_run : Element.t -> unit
val element_name : Element.t -> string
val element_state_get : Element.t -> execute_state
val element_state_set : Element.t -> execute_state -> unit
val element_dependents : Element.t -> Element.t list
val element_successors : Element.t -> Element.t list
val element_unfinished_set : Element.t -> int -> unit
val element_unfinished_fetch_and_add : Element.t -> int -> int

val group_name : Group.t -> string
val group_state_get : Group.t -> execute_state
val group_state_set : Group.t -> execute_state -> unit
val group_elements : Group.t -> Element.t list
val group_unfinished_set : Group.t -> int -> unit
val group_unfinished_decr : Group.t -> unit
val group_unfinished_fetch_and_add : Group.t -> int -> int
