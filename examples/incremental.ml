(* Linear chain: first full run, then incremental runs after extending the tail. *)
module G = Domainsgraph.Graph
module D = Domainsgraph.Dict
module P = Domainsgraph.Pool

let rec spin = function 0 -> () | n -> spin (n - 1)

let () =
  let g = G.create_graph () in
  let t1 =
    G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[]
      ~func:(fun () ->
        spin 200_000;
        print_endline "task1")
      ()
  in
  let t2 =
    G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[ t1 ]
      ~func:(fun () ->
        spin 200_000;
        print_endline "task2")
      ()
  in
  let t3 =
    G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[ t2 ]
      ~func:(fun () ->
        spin 400_000;
        print_endline "task3")
      ()
  in
  let t4 =
    G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[ t3 ]
      ~func:(fun () ->
        spin 50_000;
        print_endline "task4")
      ()
  in
  let pool = P.create 2 in
  P.run ~graph:g ~pool ();
  P.run ~graph:g ~pool ~incr:true ();
  print_endline "--- extend graph ---";
  let t5 =
    G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[ t4 ]
      ~func:(fun () ->
        spin 50_000;
        print_endline "task5")
      ()
  in
  let _t6 =
    G.add_task ~graph:g ~name:"t6" ~key:D.unit_key ~deps:[ t5 ]
      ~func:(fun () ->
        spin 50_000;
        print_endline "task6")
      ()
  in
  print_endline (G.to_dot_with_state ~graph:g);
  P.run ~graph:g ~pool ~incr:true ();
  try P.destroy pool with Exit -> ()
