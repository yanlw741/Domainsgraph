# Domainsgraph

Source repository: [https://github.com/yanlw741/domainsgraph](https://github.com/yanlw741/domainsgraph).

[简体中文说明](README.zh.md)

OCaml 5 library: build a **task dependency graph**, run it on a **pool of domains** (parallel scheduler with work stealing), optionally in **incremental** mode. Execution uses [Saturn](https://github.com/ocaml-multicore/saturn) multi-producer channels and [domain-local-await](https://github.com/ocaml-multicore/domain-local-await) for blocking.

## Features

- **DAG tasks** with explicit dependencies, typed results via `Dict.key`, and `Graph.read` / `Graph.write` between tasks.
- **Heterogeneous task results**: each task still uses the abstract `Graph.task` handle, but stored outcomes use `Graph.meta` as a GADT-style existential, `M : 'a Dict.key * 'a -> meta`, so different nodes can carry different payload types in one graph without a single global result type. `Dict.key` together with `Graph.read` / `Graph.write` re-introduces `'a` only at call sites that supply the matching key—typed access without ad-hoc casts.
- **Branches** (`Graph.add_branch`): boolean condition selects `~on_false` or `~on_true`.
- **Groups** (`Graph.add_group`, `Graph.add_group_members`): clustered subgraphs; optional `~partincr` for incremental rescoping.
- **Loops** (`Graph.add_loop`): condition drives re-entry into a “body” task or exit to a tail task.
- **Declare/configure** workflow (`declare_task`, `configure_task`, `depends_on`, `mark_ready`) for graphs built in stages.
- **Graphviz**: `Graph.to_dot` / `Graph.to_dot_with_state` for debugging and for inspecting `execute_state` during incremental tuning.

## Build and test

```bash
dune build
dune runtest
```

Requirements: OCaml ≥ 5.1, `dune`, `saturn`, `domain-local-await` (see `domainsgraph.opam`).

## API documentation (odoc)

Install the documentation tool, then build HTML under `_build/default/_doc`:

```bash
opam install odoc
dune build @doc
```

Open `_build/default/_doc/_html/domainsgraph/Domainsgraph/index.html` (paths may vary slightly by dune version). The `.mli` files document **`Pool.run`** incremental semantics, **`Graph.add_task`** metadata for incremental comparison, and related entry points.

## Examples

Runnable programs live in `examples/` (derived from `test/test_domainsgraph.ml` scenarios):

| Example | Command | Topic |
|--------|---------|--------|
| Basic DAG | `dune exec examples/basic_dag.exe` | Linear/join dependencies |
| Branch | `dune exec examples/branch.exe` | `add_branch`, `read`, mixed full + incremental runs |
| Group | `dune exec examples/group.exe` | `add_group` with `~partincr`, `add_group_members`, `depends_on` |
| Loop | `dune exec examples/loop.exe` | `add_loop`, counter in task meta |
| Incremental | `dune exec examples/incremental.exe` | Repeated `~incr:true` after extending the graph |

### Incremental mode (short version)

- Use `Pool.run ~incr:true` when you **mutate the same graph** (new tasks, edges, or group members) and want the scheduler to **reuse** prior work where stored task metadata (`Graph.meta`, compared with `Graph.equal_meta`) is unchanged.
- Prefer **small, stable** value types in `meta` so polymorphic `(=)` matches your intent; large or approximate types make propagation costly or surprising.
- Use `Graph.to_dot_with_state` to see per-task states (`Ready`, `Done`, `Incoming`, `Stale`, `Fresh`) while iterating on a graph.
- **`Pool.destroy`**: workers shut down with `Exit`, which can surface from `Domain.join`. The examples use `try Pool.destroy pool with Exit -> ()` so the process exits with code 0.

## Minimal program

```ocaml
module G = Domainsgraph.Graph
module D = Domainsgraph.Dict
module P = Domainsgraph.Pool

let () =
  let g = G.create_graph () in
  let t1 =
    G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[]
      ~func:(fun () -> print_endline "hello")
      ()
  in
  let _t2 =
    G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[ t1 ]
      ~func:(fun () -> print_endline "world")
      ()
  in
  let pool = P.create 2 in
  P.run ~graph:g ~pool ();
  try P.destroy pool with Exit -> ()
```

## API rename (migration)

| Before | After |
|--------|--------|
| `Graph.registerGraph` | `Graph.create_graph` |
| `Graph.registerTask` … `~precede:` | `Graph.add_task` … `~deps:` |
| `Graph.preceded a b` (a depends on b) | `Graph.depends_on ~task:a ~on:b` |
| `Graph.declareTask` | `Graph.declare_task` |
| `Graph.configTask` | `Graph.configure_task` |
| `Graph.activate` | `Graph.mark_ready` |
| `Graph.registerGroup` … `~tasks:` | `Graph.add_group` … `~members:` |
| `Graph.addMember` | `Graph.add_group_members` |
| `Graph.reverseGroup` | `Graph.flip_group_edges` |
| `Graph.registerBranch` … `~no_yes:[no; yes]` | `Graph.add_branch` … `~on_false:no ~on_true:yes` |
| `Graph.registerLoop` | `Graph.add_loop` |
| `Graph.showGraph` | `Graph.to_dot` |
| `Graph.showGraphStatus` | `Graph.to_dot_with_state` |
| `Pool.registerPool` | `Pool.create` |
| `Pool.destroyPool` | `Pool.destroy` |
| `Pool.pauseRun` | `Pool.pause_run` |
| `Pool.continueRun` | `Pool.continue_run` |
| `Pool.resumeRun` | `Pool.resume_run` |

Branch semantics: `add_branch` wires the decision so that when the condition is **false**, `on_false` runs; when **true**, `on_true` runs (same as the old `[no; yes]` list order).

## License

This project is licensed under the MIT License; see [LICENSE](LICENSE).

## Authors

LingWei Yan (see `dune-project` / `domainsgraph.opam`).
