(* Loop: condition drives either re-entering a group or exiting to a tail task. *)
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
    G.add_task ~graph:g ~name:"t2" ~key:D.int_key ~deps:[ t1 ]
      ~func:(fun () ->
        print_endline "task2";
        3)
      ()
  in
  let t3 =
    G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[ t1 ]
      ~func:(fun () -> print_endline "task3")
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
    G.add_task ~graph:g ~name:"c3" ~key:D.unit_key ~deps:[ c2 ]
      ~func:(fun () -> print_endline "c3")
      ()
  in
  let cluster_1 =
    G.add_group ~partincr:true ~graph:g ~name:"cluster_1"
      ~members:[ c1; c2; c3 ] ~deps:[ t2 ] ()
  in
  let t4 =
    G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[]
      ~func:(fun () -> print_endline "task4")
      ()
  in
  let _cond_1 =
    G.add_loop ~graph:g ~name:"cond_1" ~yes:cluster_1 ~no:t4 (fun () ->
        print_endline "cond_1";
        let v = G.read ~key:D.int_key ~task:t2 in
        if v = 0 then false
        else
          let (_ : unit) = G.write ~key:D.int_key ~task:t2 ~value:(v - 1) in
          true)
  in
  let _t5 =
    G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[ t4; t3 ]
      ~func:(fun () -> print_endline "task5")
      ()
  in
  print_endline (G.to_dot ~graph:g);
  let pool = P.create 2 in
  P.run ~graph:g ~pool ();
  let c4 =
    G.add_task ~graph:g ~name:"c4" ~key:D.unit_key ~deps:[ c2 ]
      ~func:(fun () -> print_endline "c4")
      ()
  in
  G.depends_on ~task:c3 ~on:c4;
  G.add_group_members ~group:cluster_1 ~tasks:[ c4 ];
  print_endline (G.to_dot_with_state ~graph:g);
  P.run ~graph:g ~pool ~incr:true ();
  print_endline (G.to_dot_with_state ~graph:g);
  try P.destroy pool with Exit -> ()
