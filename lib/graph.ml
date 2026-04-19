type meta = M : 'a Dict.key * 'a -> meta

type promise_state =
  | Returned of meta
  | Raised of exn * Printexc.raw_backtrace

type promise = promise_state Atomic.t

type job = {
  mutable func : unit -> unit;
  promise : promise;
}

type execute_state = Ready | Done | Incoming | Stale | Fresh

module Element = struct
  type t = {
    job : job;
    mutable dependents : t list;
    mutable successors : t list;
    unfinished_num : int Atomic.t;
    name : string;
    mutable state : execute_state;
  }
end

module Group = struct
  type t = {
    mutable elements : Element.t list;
    unfinished_num : int Atomic.t;
    name : string;
    mutable state : execute_state;
  }
end

type tnode =
  | Element of Element.t
  | Group of Group.t

type behavior =
  | Execute
  | Decision
  | Branch
  | Member

type task = {
  graph_id : int;
  tnode : tnode;
  mutable behavior : behavior;
  mutable dependents : task list;
  mutable successors : task list;
  partincr : bool;
  unfinished_num : int Atomic.t;
}

type t = {
  id : int;
  mutable tasks : task list;
  name : string;
}

let graph_table = Hashtbl.create 10
let graph_counter = ref 0

let get_name task =
  match task.tnode with
  | Element e -> e.name
  | Group g -> g.name

let get_state task =
  match task.tnode with
  | Element e -> e.state
  | Group g -> g.state

let set_state task state =
  match task.tnode with
  | Element e -> e.state <- state
  | Group g -> g.state <- state

let get_element_meta (e : Element.t) =
  match Atomic.get e.job.promise with
  | Returned m -> Some m
  | _ -> None

let get_task_meta task =
  match task.tnode with
  | Element e -> get_element_meta e
  | _ -> None

let equal_meta m1 m2 =
  match m1, m2 with
  | Some (M (k1, v1)), Some (M (k2, v2)) -> (
      match Type.Id.provably_equal (Dict.id k1) (Dict.id k2) with
      | Some Type.Equal -> v1 = v2
      | None -> false)
  | _, _ -> false

let create_graph ?(name = "graph") () =
  incr graph_counter;
  let new_graph = { id = !graph_counter; tasks = []; name } in
  Hashtbl.add graph_table new_graph.id new_graph;
  new_graph

let tasks graph = graph.tasks

let make_promise_state k = M (k, Dict.default k)

(** Run [f], store result in [p], or store exception with backtrace on failure. *)
let run_task_body (type a) name (k : a Dict.key) (f : unit -> a) (p : promise) =
  try
    let v = f () in
    let p' = M (k, v) in
    Atomic.set p (Returned p')
  with exn ->
    let backtrace = Printexc.get_raw_backtrace () in
    Printf.eprintf "[FAILED] %s: %s\n" name (Printexc.to_string exn);
    Atomic.set p (Raised (exn, backtrace))

let make_element (type a) ~name ~(key : a Dict.key) ~(func : unit -> a) : Element.t =
  let promise = Atomic.make (Returned (make_promise_state key)) in
  let func = fun () -> run_task_body name key func promise in
  let job = { func; promise } in
  {
    job;
    dependents = [];
    successors = [];
    unfinished_num = Atomic.make 0;
    name;
    state = Ready;
  }

(** Wire [succ] after [pred] at both task and (when both are elements) element level. *)
let link_dependency ~(succ : task) ~(pred : task) =
  if
    succ.graph_id = pred.graph_id
    && pred.behavior <> Decision
    && succ.behavior <> Branch
  then begin
    succ.dependents <- pred :: succ.dependents;
    pred.successors <- succ :: pred.successors;
    set_state succ Ready;
    set_state pred Ready;
    match succ.tnode, pred.tnode with
    | Element e1, Element e2 ->
        e1.dependents <- e2 :: e1.dependents;
        e2.successors <- e1 :: e2.successors
    | _, _ -> ()
  end
  else if succ.graph_id <> pred.graph_id then raise (Error.E Error.Different_graphs)
  else raise (Error.E Error.Invalid_precedence)

let depends_on ~task ~on:pred = link_dependency ~succ:task ~pred

let add_task :
    type a.
    graph:t ->
    name:string ->
    key:a Dict.key ->
    deps:task list ->
    ?partincr:bool ->
    func:(unit -> a) ->
    unit ->
    task =
 fun ~graph ~name ~key ~deps ?(partincr = false) ~func () ->
  let element = make_element ~name ~key ~func in
  let task =
    {
      graph_id = graph.id;
      tnode = Element element;
      behavior = Execute;
      dependents = [];
      successors = [];
      partincr;
      unfinished_num = Atomic.make 0;
    }
  in
  graph.tasks <- task :: graph.tasks;
  List.iter (fun pred -> depends_on ~task ~on:pred) deps;
  task

let add_group ~graph ~name ~members ~deps ?(partincr = false) () =
  let elements =
    List.fold_left
      (fun acc task ->
        Atomic.set task.unfinished_num (-1);
        task.behavior <- Member;
        match task.tnode with
        | Element e -> e :: acc
        | Group _ -> acc)
      [] members
  in
  let group : Group.t =
    { elements; unfinished_num = Atomic.make 0; name; state = Ready }
  in
  let task =
    {
      graph_id = graph.id;
      tnode = Group group;
      behavior = Execute;
      dependents = [];
      successors = [];
      partincr;
      unfinished_num = Atomic.make 0;
    }
  in
  graph.tasks <- task :: graph.tasks;
  List.iter (fun pred -> depends_on ~task ~on:pred) deps;
  task

let flip_group_edges ~group =
  match group.tnode with
  | Element _ -> ()
  | Group g ->
      List.iter
        (fun (e : Element.t) ->
          let tmp = e.dependents in
          e.dependents <- e.successors;
          e.successors <- tmp)
        g.elements

let add_group_members ~group ~tasks =
  let elements =
    List.fold_left
      (fun acc task ->
        task.behavior <- Member;
        set_state task Ready;
        Atomic.set task.unfinished_num (-1);
        match task.tnode with
        | Element e -> e :: acc
        | Group _ -> acc)
      [] tasks
  in
  match group.tnode with
  | Element _ -> raise (Error.E Error.Not_a_group)
  | Group g ->
      g.elements <- elements @ g.elements;
      set_state group Ready

let add_branch ~graph ~name ~deps ~on_false ~on_true (condition : unit -> bool) =
  List.iter
    (fun t ->
      Atomic.set t.unfinished_num (-2);
      t.behavior <- Branch)
    [ on_false; on_true ];
  let element = make_element ~name ~key:Dict.bool_key ~func:condition in
  let task =
    {
      graph_id = graph.id;
      tnode = Element element;
      behavior = Decision;
      dependents = [];
      successors = [ on_false; on_true ];
      partincr = false;
      unfinished_num = Atomic.make 0;
    }
  in
  graph.tasks <- task :: graph.tasks;
  List.iter (fun pred -> depends_on ~task ~on:pred) deps;
  task

let add_loop ~graph ~name ~yes ~no (condition : unit -> bool) =
  Atomic.set no.unfinished_num (-2);
  no.behavior <- Branch;
  let element = make_element ~name ~key:Dict.bool_key ~func:condition in
  let task =
    {
      graph_id = graph.id;
      tnode = Element element;
      behavior = Decision;
      dependents = [];
      successors = [ no; yes ];
      partincr = false;
      unfinished_num = Atomic.make 0;
    }
  in
  graph.tasks <- task :: graph.tasks;
  depends_on ~task ~on:yes;
  task

let declare_task ~graph ~name ?(partincr = false) () =
  let element = make_element ~name ~key:Dict.unit_key ~func:(fun () -> ()) in
  let task =
    {
      graph_id = graph.id;
      tnode = Element element;
      behavior = Execute;
      dependents = [];
      successors = [];
      partincr;
      unfinished_num = Atomic.make 0;
    }
  in
  graph.tasks <- task :: graph.tasks;
  task

let configure_task (type a) ~task ~key (func : unit -> a) =
  match task.tnode with
  | Element e ->
      Atomic.set e.job.promise (Returned (make_promise_state key));
      e.job.func <- fun () -> run_task_body e.name key func e.job.promise
  | Group _ -> ()

let mark_ready ~task = set_state task Ready

let read (type a) ~task ~(key : a Dict.key) =
  match task.tnode with
  | Element { job; _ } -> (
      let old = Atomic.get job.promise in
      match old with
      | Returned (M (k', v)) -> (
          match Type.Id.provably_equal (Dict.id key) (Dict.id k') with
          | Some Type.Equal -> (v : a)
          | None -> raise (Error.E Error.Type_mismatch))
      | Raised (exn, bt) -> Printexc.raise_with_backtrace exn bt)
  | Group _ -> raise (Error.E Error.Not_an_element)

let write (type a) ~task ~(value : a) ~(key : a Dict.key) =
  match task.tnode with
  | Element { job; _ } -> (
      let old = Atomic.get job.promise in
      match old with
      | Returned (M (k', _)) -> (
          match Type.Id.provably_equal (Dict.id key) (Dict.id k') with
          | Some Type.Equal ->
              let new_promise_state = Returned (M (key, value)) in
              if not (Atomic.compare_and_set job.promise old new_promise_state) then
                raise (Error.E Error.Concurrent_write)
          | None -> raise (Error.E Error.Type_mismatch))
      | Raised (exn, bt) -> Printexc.raise_with_backtrace exn bt)
  | Group _ -> raise (Error.E Error.Not_an_element)

(** Append DOT lines for one task's outgoing edges (task-level and group-internal). *)
let dot_emit_edges buffer (task : task) =
  match task.tnode with
  | Element { name; _ } ->
      List.iteri
        (fun index next ->
          let next_name = get_name next in
          match task.behavior with
          | Decision ->
              Buffer.add_string buffer
                (Printf.sprintf "%s -> %s [style=dashed, label=\"%d\"] ;\n" name
                   next_name index)
          | _ ->
              Buffer.add_string buffer (Printf.sprintf "%s -> %s;\n" name next_name))
        task.successors
  | Group { name; elements; _ } ->
      Buffer.add_string buffer (Printf.sprintf "subgraph cluster_%s { \n" name);
      Buffer.add_string buffer
        (Printf.sprintf "  %s [label=\"Group %s\", style=filled]; \n" name name);
      List.iter
        (fun (e1 : Element.t) ->
          List.iter
            (fun (e2 : Element.t) ->
              Buffer.add_string buffer (Printf.sprintf "  %s -> %s;\n" e1.name e2.name))
            e1.successors)
        elements;
      Buffer.add_string buffer "}\n";
      List.iter
        (fun next ->
          let next_name = get_name next in
          Buffer.add_string buffer (Printf.sprintf "%s -> %s;\n" name next_name))
        task.successors

(** Collect non-[Member] tasks for the DOT view and declare node shapes. *)
let dot_collect_nodes buffer acc tasks =
  let rec loop acc tasks =
    match tasks with
    | [] -> acc
    | t :: ts ->
        let name = get_name t in
        match t.behavior with
        | Member -> loop acc ts
        | Decision ->
            Buffer.add_string buffer
              (Printf.sprintf "%s [shape=diamond, style=filled];\n" name);
            loop (t :: acc) ts
        | _ ->
            Buffer.add_string buffer (Printf.sprintf "%s [style=filled];\n" name);
            loop (t :: acc) ts
  in
  loop acc tasks

let to_dot ~graph =
  let buffer = Buffer.create 1024 in
  Buffer.add_string buffer
    (Printf.sprintf "digraph G_%s {\nrankdir=LR;\n" graph.name);
  let visible = dot_collect_nodes buffer [] graph.tasks in
  List.iter (dot_emit_edges buffer) visible;
  Buffer.add_string buffer "}\n";
  Buffer.contents buffer

let dot_state_style (e : Element.t) =
  match e.state with
  | Ready -> ("blue", "Ready", "white", "box")
  | Done -> (
      match Atomic.get e.job.promise with
      | Returned (M (key, value)) ->
          let s_v = Dict.to_string key value in
          ("green", "Done: " ^ s_v, "white", "ellipse")
      | Raised (_, _) -> ("red", "Raised", "lightcoral", "diamond"))
  | Stale -> (
      match Atomic.get e.job.promise with
      | Returned (M (key, value)) ->
          let s_v = Dict.to_string key value in
          ("orange", "Stale: " ^ s_v, "white", "parallelogram")
      | Raised (_, _) -> ("red", "Raised", "lightcoral", "parallelogram"))
  | Fresh -> (
      match Atomic.get e.job.promise with
      | Returned (M (key, value)) ->
          let s_v = Dict.to_string key value in
          ("purple", "Fresh: " ^ s_v, "white", "hexagon")
      | Raised (_, _) -> ("red", "Raised", "lightcoral", "hexagon"))
  | Incoming -> (
      match Atomic.get e.job.promise with
      | Returned (M (key, value)) ->
          let s_v = Dict.to_string key value in
          ("black", "Fresh: " ^ s_v, "white", "hexagon")
      | Raised (_, _) -> ("red", "Raised", "lightcoral", "hexagon"))

(** Emit styled nodes for elements; keep groups as cluster containers in [to_dot_with_state]. *)
let dot_emit_status_nodes buffer acc tasks =
  let rec filter acc tasks =
    match tasks with
    | [] -> acc
    | t :: ts -> (
        match t.tnode with
        | Element e ->
            let color, tooltip, fillcolor, shape = dot_state_style e in
            (match t.behavior with
            | Member ->
                Buffer.add_string buffer
                  (Printf.sprintf
                     "%s [color=chocolate, shape=%s, style=filled, fillcolor=%s, \
                      label=\"%s\\n%s\", fontsize=14, fontcolor=black];\n"
                     e.name shape fillcolor e.name tooltip);
                filter acc ts
            | Decision ->
                Buffer.add_string buffer
                  (Printf.sprintf
                     "%s [color=%s, shape=diamond, style=filled, fillcolor=%s, \
                      label=\"%s\\n%s\", fontsize=14, fontcolor=black];\n"
                     e.name color fillcolor e.name tooltip);
                filter (t :: acc) ts
            | _ ->
                Buffer.add_string buffer
                  (Printf.sprintf
                     "%s [color=%s, shape=%s, style=filled, fillcolor=%s, \
                      label=\"%s\\n%s\", fontsize=14, fontcolor=black];\n"
                     e.name color shape fillcolor e.name tooltip);
                filter (t :: acc) ts)
        | Group _ -> filter (t :: acc) ts)
  in
  filter acc tasks

let dot_emit_status_edges buffer (task : task) =
  match task.tnode with
  | Element e ->
      List.iteri
        (fun index next ->
          let next_name = get_name next in
          match task.behavior with
          | Decision ->
              Buffer.add_string buffer
                (Printf.sprintf
                   "%s -> %s [color=blue, style=dashed, penwidth=2, label=\"%d\"];\n"
                   e.name next_name index)
          | _ ->
              Buffer.add_string buffer
                (Printf.sprintf "%s -> %s [color=gray, style=solid, penwidth=2];\n"
                   e.name next_name))
        task.successors
  | Group { name; elements; _ } ->
      Buffer.add_string buffer (Printf.sprintf "subgraph cluster_%s { \n" name);
      Buffer.add_string buffer
        (Printf.sprintf "label = \"Group %s\";\n color=blue;\n" name);
      Buffer.add_string buffer
        (Printf.sprintf
           "%s [color=blue, shape=box, style=filled, label=\"Group %s\", fontsize=14, \
            fontcolor=white];\n"
           name name);
      List.iter
        (fun (e1 : Element.t) ->
          List.iter
            (fun (e2 : Element.t) ->
              Buffer.add_string buffer
                (Printf.sprintf "  %s -> %s [style=solid, penwidth=1];\n" e1.name
                   e2.name))
            e1.successors)
        elements;
      Buffer.add_string buffer "}\n";
      List.iter
        (fun next ->
          let next_name = get_name next in
          Buffer.add_string buffer
            (Printf.sprintf "%s -> %s [color=gray, style=solid, penwidth=2];\n" name
               next_name))
        task.successors

(** Graphviz with execute_state and last known result per element. *)
let to_dot_with_state ~graph =
  let buffer = Buffer.create 1024 in
  Buffer.add_string buffer
    (Printf.sprintf "digraph G_%s {\nrankdir=LR;\n" graph.name);
  let visible = dot_emit_status_nodes buffer [] graph.tasks in
  List.iter (dot_emit_status_edges buffer) visible;
  Buffer.add_string buffer "}\n";
  Buffer.contents buffer

let task_behavior t = t.behavior
let task_set_behavior t b = t.behavior <- b
let task_partincr t = t.partincr

let task_dependents t = t.dependents
let task_successors t = t.successors

let task_unfinished_get t = Atomic.get t.unfinished_num
let task_unfinished_set t v = Atomic.set t.unfinished_num v
let task_unfinished_fetch_and_add t d = Atomic.fetch_and_add t.unfinished_num d
let task_unfinished_incr t = Atomic.incr t.unfinished_num

let task_view t =
  match t.tnode with
  | Element e -> `Element e
  | Group g -> `Group g

let element_run (e : Element.t) = e.job.func ()
let element_name (e : Element.t) = e.name
let element_state_get (e : Element.t) = e.state
let element_state_set (e : Element.t) s = e.state <- s
let element_dependents (e : Element.t) = e.dependents
let element_successors (e : Element.t) = e.successors
let element_unfinished_set (e : Element.t) v = Atomic.set e.unfinished_num v

let element_unfinished_fetch_and_add (e : Element.t) d =
  Atomic.fetch_and_add e.unfinished_num d

let group_name (g : Group.t) = g.name
let group_state_get (g : Group.t) = g.state
let group_state_set (g : Group.t) s = g.state <- s
let group_elements (g : Group.t) = g.elements
let group_unfinished_set (g : Group.t) v = Atomic.set g.unfinished_num v
let group_unfinished_decr (g : Group.t) = Atomic.decr g.unfinished_num

let group_unfinished_fetch_and_add (g : Group.t) d =
  Atomic.fetch_and_add g.unfinished_num d
