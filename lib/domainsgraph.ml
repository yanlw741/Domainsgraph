(** Parallel task graphs on OCaml 5 [Domain]s.

    {ul
    {- {!module:Dict} — typed keys and default values for task results}
    {- {!module:Graph} — build tasks, dependencies, groups, branches, and loops}
    {- {!module:Pool} — run a graph on a domain pool (normal or incremental)}
    {- {!module:Error} — stable error variants}}

    See the package README and the [examples/] directory at the repository root
    for runnable walkthroughs. Incremental execution is documented on
    {!Pool.run}. *)

module Dict = Dict
module Graph = Graph
module Pool = Pool
module Error = Error