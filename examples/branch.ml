(* Branch: a task produces an int; a decision runs either [on_true] or [on_false]. *)
module G = Domainsgraph.Graph
module D = Domainsgraph.Dict
module P = Domainsgraph.Pool

let () =
  let g = G.create_graph () in
  let t1 =
    G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[]
      ~func:(fun () -> print_endline "task1")
      ()
  in
  let t2 =
    G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[ t1 ]
      ~func:(fun () -> print_endline "task2")
      ()
  in
  let t3 =
    G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[ t1 ]
      ~func:(fun () -> print_endline "task3")
      ()
  in
  let t4 =
    G.add_task ~graph:g ~name:"t4" ~key:D.int_key ~deps:[ t2; t3 ]
      ~func:(fun () ->
        print_endline "task4";
        1)
      ()
  in
  let c1 =
    G.add_task ~graph:g ~name:"c1" ~key:D.unit_key ~deps:[]
      ~func:(fun () -> print_endline "c1")
      ()
  in
  let c2 =
    G.add_task ~graph:g ~name:"c2" ~key:D.unit_key ~deps:[]
      ~func:(fun () -> print_endline "c2")
      ()
  in
  let cond_1 =
    G.add_branch ~graph:g ~name:"cond_1" ~deps:[ t4 ] ~on_false:c2 ~on_true:c1
      (fun () ->
        print_endline "cond_1";
        let v : int = G.read ~key:D.int_key ~task:t4 in
        if v = 0 then false else true)
  in
  let pool = P.create 2 in
  P.run ~graph:g ~pool ();
  let t5 =
    G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[]
      ~func:(fun () -> print_endline "task5")
      ()
  in
  G.depends_on ~task:cond_1 ~on:t5;
  print_endline (G.to_dot ~graph:g);
  P.run ~graph:g ~pool ~incr:true ();
  P.run ~graph:g ~pool ~incr:true ();
  P.run ~graph:g ~pool ();
  try P.destroy pool with Exit -> ()
