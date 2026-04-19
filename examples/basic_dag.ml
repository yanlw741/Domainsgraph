(* Minimal DAG: several tasks with a join (t4 after t2 and t3). *)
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
  let _t4 =
    G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[ t2; t3 ]
      ~func:(fun () -> print_endline "task4")
      ()
  in
  let pool = P.create 2 in
  P.run ~graph:g ~pool ();
  (* Worker shutdown raises [Exit] through [Domain.join]; ignore for exit 0. *)
  try P.destroy pool with Exit -> ()
