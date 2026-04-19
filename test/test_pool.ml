module G = Domainsgraph.Graph
module D = Domainsgraph.Dict
module P = Domainsgraph.Pool

let test_pool() = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "task2") () in
  let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t2] ~func:(fun () -> print_endline " task3 ") () in
  let t6 = G.add_task ~graph:g ~name:"t6" ~key:D.unit_key ~deps:[t2] ~func:(fun () -> print_endline " task6 ") () in
  let cluster_1 = G.add_group ~graph:g ~name:"cluster_1" ~members:[t2; t3; t6] ~deps:[t1] () in
  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[cluster_1] ~func:(fun () -> print_endline " task4 ") () in
  let t5 = G.add_task ~graph:g ~name:"t5" ~key:D.int_key ~deps:[] ~func:(fun () -> print_endline " task5 "; 1) () in
  let cond_1 = G.add_branch ~graph:g ~name:"cond_1" ~deps:[t4] ~on_false:cluster_1 ~on_true:t5 (fun () ->
    let v:int = G.read ~key:D.int_key ~task:t5  in
    if v = 0 then 
      false
    else 
      true 
  ) in
  print_endline (G.to_dot ~graph:g);
  print_endline (G.to_dot_with_state ~graph:g)

let incr1 () = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> print_endline "task2") () in
  let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t1] ~func:(fun () ->  print_endline "task3") () in
  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[t2;t3] ~func:(fun () -> print_endline "task4") () in
  let p = P.create 2 in
  P.run ~graph:g ~pool:p ~incr:false ();  
  print_endline "";
  G.mark_ready ~task:t3;
  P.run ~graph:g ~pool:p ~incr:true ()


let incr2 () = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~partincr:true ~func:(fun () -> print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[t1] ~partincr:true ~func:(fun () -> print_endline "task2") () in
  let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t1] ~partincr:true ~func:(fun () ->  print_endline "task3") () in
  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[t2;t3] ~partincr:true ~func:(fun () -> print_endline "task4") () in
  let p = P.create 2 in
  P.run ~graph:g ~pool:p ~incr:false ();  
  print_endline "";
  G.mark_ready ~task:t3;
  P.run ~graph:g ~pool:p ~incr:true ()  

let () = incr2()