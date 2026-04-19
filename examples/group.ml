(* Group: internal cluster of tasks; incremental run after adding members and edges. *)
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
  let c1 =
    G.add_task ~graph:g ~name:"c1" ~key:D.unit_key ~deps:[]
      ~func:(fun () -> print_endline "c1")
      ()
  in
  let c2 =
    G.add_task ~graph:g ~name:"c2" ~key:D.unit_key ~deps:[ c1 ]
      ~func:(fun () -> print_endline "c2")
      ()
  in
  let c3 =
    G.add_task ~graph:g ~name:"c3" ~key:D.unit_key ~deps:[ c1 ]
      ~func:(fun () -> print_endline "c3")
      ()
  in
  let c4 =
    G.add_task ~graph:g ~name:"c4" ~key:D.unit_key ~deps:[ c2 ]
      ~func:(fun () -> print_endline "c4")
      ()
  in
  let c5 =
    G.add_task ~graph:g ~name:"c5" ~key:D.unit_key ~deps:[ c4; c3 ]
      ~func:(fun () -> print_endline "c5")
      ()
  in
  let cluster_1 =
    G.add_group ~partincr:true ~graph:g ~name:"cluster_1"
      ~members:[ c1; c2; c3; c4; c5 ] ~deps:[ t1 ] ()
  in
  let _t4 =
    G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[ cluster_1; t2 ]
      ~func:(fun () -> print_endline "task4 ")
      ()
  in
  let pool = P.create 2 in
  P.run ~graph:g ~pool ();
  let c6 =
    G.add_task ~graph:g ~name:"c6" ~key:D.unit_key ~deps:[ c2 ]
      ~func:(fun () -> print_endline "c6")
      ()
  in
  let c7 =
    G.add_task ~graph:g ~name:"c7" ~key:D.unit_key ~deps:[ c6 ]
      ~func:(fun () -> print_endline "c7")
      ()
  in
  G.depends_on ~task:c4 ~on:c6;
  G.add_group_members ~group:cluster_1 ~tasks:[ c6; c7 ];
  print_endline (G.to_dot_with_state ~graph:g);
  P.run ~graph:g ~pool ~incr:true ();
  print_endline (G.to_dot_with_state ~graph:g);
  try P.destroy pool with Exit -> ()
