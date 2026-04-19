# domainsgraph

[English README](README.md)

源码仓库：[https://github.com/yanlw741/domainsgraph](https://github.com/yanlw741/domainsgraph)

面向 OCaml 5 的库：构建**任务依赖图**，在**多 Domain 线程池**上运行（支持 work stealing 的并行调度器），并可选**增量**执行模式。底层使用 [Saturn](https://github.com/ocaml-multicore/saturn) 多生产者通道与 [domain-local-await](https://github.com/ocaml-multicore/domain-local-await) 处理阻塞。

## 功能特性

- **DAG 任务**：显式依赖、`Dict.key` 表达的类型化结果，以及任务间的 `Graph.read` / `Graph.write`。
- **异构任务结果**：任务仍通过抽象的 `Graph.task` 句柄引用，但持久化的结果使用 `Graph.meta`，以 GADT 风格的存在包装 `M : 'a Dict.key * 'a -> meta` 存储——同一图中不同节点可携带不同的 `'a`，而不必把整个 DAG 绑死在单一结果类型上。`Dict.key` 与 `Graph.read` / `Graph.write` 仅在调用方提供**匹配的 key** 时还原 `'a`，从而在异构图上获得类型安全访问，避免随意强制转换。
- **分支**（`Graph.add_branch`）：布尔条件选择执行 `~on_false` 或 `~on_true`。
- **分组**（`Graph.add_group`、`Graph.add_group_members`）：子图聚簇；可选 `~partincr` 以支持增量场景下的局部重算范围。
- **循环**（`Graph.add_loop`）：由条件决定再次进入“循环体”任务或退出到尾部任务。
- **声明/配置**流程（`declare_task`、`configure_task`、`depends_on`、`mark_ready`）：分阶段构建图。
- **Graphviz**：`Graph.to_dot` / `Graph.to_dot_with_state` 用于调试，以及在调增量行为时查看各任务的 `execute_state`。

## 构建与测试

```bash
dune build
dune runtest
```

环境要求：OCaml ≥ 5.1、`dune`、`saturn`、`domain-local-await`（见 `domainsgraph.opam`）。

## API 文档（odoc）

安装文档工具后，在 `_build/default/_doc` 下生成 HTML：

```bash
opam install odoc
dune build @doc
```

在浏览器中打开 `_build/default/_doc/_html/domainsgraph/Domainsgraph/index.html`（具体路径可能随 dune 版本略有不同）。`.mli` 中对 **`Pool.run`** 的增量语义、**`Graph.add_task`** 与增量比较所用的元数据等有说明。

## 示例

可执行示例位于 `examples/`（由 `test/test_domainsgraph.ml` 中的场景提炼）：

| 示例 | 命令 | 主题 |
|--------|---------|--------|
| 基本 DAG | `dune exec examples/basic_dag.exe` | 线性 / 汇合依赖 |
| 分支 | `dune exec examples/branch.exe` | `add_branch`、`read`、全量与增量混合运行 |
| 分组 | `dune exec examples/group.exe` | `add_group` 与 `~partincr`、`add_group_members`、`depends_on` |
| 循环 | `dune exec examples/loop.exe` | `add_loop`、在任务元数据中的计数器 |
| 增量 | `dune exec examples/incremental.exe` | 扩展图后反复 `~incr:true` |

### 增量模式（简述）

- 在**同一张图**上继续改动（新任务、新边、新分组成员）并希望调度器在存储的任务元数据（`Graph.meta`，经 `Graph.equal_meta` 比较）未变时**尽量复用**已有工作时，使用 `Pool.run ~incr:true`。
- `meta` 中承载的值类型应尽量**小且稳定**，以便多态 `(=)` 的语义符合预期；过大或近似相等的类型会使传播代价高或行为难以预期。
- 调图时用 `Graph.to_dot_with_state` 观察各任务的 `Ready`、`Done`、`Incoming`、`Stale`、`Fresh` 等状态。
- **`Pool.destroy`**：工作域在退出循环时会使用 `Exit`，并可能经 `Domain.join` 传到调用方。示例里使用 `try Pool.destroy pool with Exit -> ()`，以便进程仍以退出码 0 结束。

## 最小示例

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

## API 重命名（迁移）

| 旧名 | 新名 |
|--------|--------|
| `Graph.registerGraph` | `Graph.create_graph` |
| `Graph.registerTask` … `~precede:` | `Graph.add_task` … `~deps:` |
| `Graph.preceded a b`（a 依赖 b） | `Graph.depends_on ~task:a ~on:b` |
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

分支语义：`add_branch` 在条件为 **false** 时走 `on_false`，为 **true** 时走 `on_true`（与旧 API 中 `[no; yes]` 列表顺序一致）。

## 许可证

本项目采用 MIT 许可证，见 [LICENSE](LICENSE)。

## 作者

LingWei Yan（亦见 `dune-project` / `domainsgraph.opam`）。
