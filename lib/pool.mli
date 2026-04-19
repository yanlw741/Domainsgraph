(** Execute a {!Graph.t} using a pool of OCaml domains. *)

type t
(** Pool handle. *)

val create : int -> t
(** Create a pool with [num_domains] worker domains.

    Raises {!Error.E} [Invalid_num_domains] if [num_domains < 0]. *)

val destroy : t -> unit
(** Tear down the pool and join worker domains.

    Implementation detail: workers exit the receive loop by raising [Exit], which
    may propagate through [Domain.join]. You may want
    [try destroy pool with Exit -> ()] in small executables so the process still
    exits with code 0. *)

val run : ?incr:bool -> graph:Graph.t -> pool:t -> unit -> unit
(** Execute all runnable tasks in [graph] on [pool].

    {b Normal mode} ([~incr:false], default): the scheduler walks the graph from
    roots toward dependents until every reachable task has finished once (for
    this invocation). Use this for a clean full run.

    {b Incremental mode} ([~incr:true]): intended for {i repeated} runs on the
    same graph after small edits (new tasks, new edges, new group members). The
    pool compares each task's previous result metadata ({!Graph.equal_meta} on
    the stored {!Graph.meta}) with the outcome of the latest execution:
    {ul
    {- If the meta is unchanged, downstream work may be skipped when the graph
       marks dependents as already satisfied.}
    {- If the meta changed, dependents can become [Stale] / [Fresh] and the
       scheduler propagates work forward along the affected frontier.}}

    {b Practical constraints for incremental runs}
    {ul
    {- Prefer stable, cheap equality for stored {!Graph.meta} (the ['a] in
       [M (key, value)] is compared with polymorphic [(=)]). Large or semantically
       approximate types can make propagation unpredictable or expensive.}
    {- Groups support partial incremental behavior via [~partincr] on
       {!Graph.add_group}; members can be rescoped when the group is extended.}
    {- After structural edits, call [run] again with [~incr:true]; mixing modes
       (full then incremental) is supported in typical test patterns, but the
       graph must remain a valid DAG with respect to the scheduler invariants.}}

    The graph's {!Graph.to_dot_with_state} output is useful to see per-task
    {!Graph.execute_state} while tuning incremental behavior. *)

val pause_run : graph:Graph.t -> pool:t -> task:Graph.task -> unit
(** Start a run and pause when [task] completes (or becomes [Fresh] in [incr] mode). *)

val continue_run : pool:t -> task:Graph.task -> unit
(** Continue a paused run until [task] completes again, then pause. *)

val resume_run : pool:t -> unit
(** Resume a paused run and continue until completion. *)
