module G = Domainsgraph.Graph
module D = Domainsgraph.Dict
module P = Domainsgraph.Pool

let rec loop n =
  match n with
  | 0 -> ()
  | _ -> loop(n-1)  

(* Task *)
let scene1() = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> loop 1000000; print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> loop 1000000; print_endline "task2") () in
  let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> loop 2000000; print_endline "task3") () in
  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[t2;t3] ~func:(fun () -> loop 100000; print_endline "task4") () in
  let p = P.create 2 in
  print_endline (G.to_dot_with_state ~graph:g);
  P.run ~graph:g ~pool:p ();
  P.run ~graph:g ~pool:p ~incr:true ();
  print_endline "";
  let t5 =  G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[t2;t3] ~func:(fun () -> loop 100000; print_endline "task5") () in
  P.run ~graph:g ~pool:p ~incr:true ();
  P.run ~graph:g ~pool:p ~incr:true ()
  (* P.pauseRun ~graph:g ~pool:p ~task:t2  *)
  (* print_endline(G.to_dot_with_state g) *)
  (* P.resumeRun ~pool:p;
  print_endline (G.to_dot_with_state ~graph:g) *)


  (* let t5 = G.add_task g "t5" D.unit_key [] (fun () -> loop 100000; print_endline "task5") in
  let t6 = G.add_task g "t6" D.unit_key [t5] (fun () -> loop 100000; print_endline "task6") in
  let t7 = G.add_task g "t7" D.unit_key [t6] (fun () -> loop 100000; print_endline "task7") in
  G.depends_on ~task:t5 ~on:t2 ;
  G.depends_on ~task:t3 ~on:t7 ;
  print_endline (G.to_dot ~graph:g);  *)
  (* P.run ~graph:g ~pool:p ~incr:true ();
  P.run ~graph:g ~pool:p ~incr:true ();
  P.run ~graph:g ~pool:p () *)

(* Branch *)
let scene2() = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> loop 100000000; print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> loop 100000000; print_endline "task2") () in
  let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> loop 2000000000; print_endline "task3") () in
  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.int_key ~deps:[t2;t3] ~func:(fun () -> print_endline "task4"; 1) () in

  let c1 = G.add_task ~graph:g ~name:"c1" ~key:D.unit_key ~deps:[] ~func:(fun () -> loop 100000000; print_endline "c1") () in
  let c2 = G.add_task ~graph:g ~name:"c2" ~key:D.unit_key ~deps:[] ~func:(fun () -> loop 100000000; print_endline "c2") () in

  let cond_1 = G.add_branch ~graph:g ~name:"cond_1" ~deps:[t4] ~on_false:c2 ~on_true:c1 (fun () ->
    print_endline "cond_1";
    let v:int = G.read ~key:D.int_key ~task:t4  in
    if v = 0 then 
      false
    else 
      true 
  ) in
  (* print_endline(G.to_dot g);  *)

  let p = P.create 2 in
  P.run ~graph:g ~pool:p ();
  print_endline "";
  let t5 = G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[] ~func:(fun () -> loop 100000; print_endline "task5") () in
  G.depends_on ~task:cond_1 ~on:t5 ;
  print_endline (G.to_dot ~graph:g);
  P.run ~graph:g ~pool:p ~incr:true ();
  P.run ~graph:g ~pool:p ~incr:true ();
  P.run ~graph:g ~pool:p ()
  (* print_endline(G.to_dot_with_state g) *)

(* Task-Group *)
let scene3 () = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> print_endline "task2") () in

  let c1 = G.add_task ~graph:g ~name:"c1" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "c1") () in
  let c2 = G.add_task ~graph:g ~name:"c2" ~key:D.unit_key ~deps:[c1] ~func:(fun () -> print_endline "c2") () in
  let c3 = G.add_task ~graph:g ~name:"c3" ~key:D.unit_key ~deps:[c1] ~func:(fun () -> print_endline "c3") () in
  let c4 = G.add_task ~graph:g ~name:"c4" ~key:D.unit_key ~deps:[c2] ~func:(fun () -> print_endline "c4") () in
  let c5 = G.add_task ~graph:g ~name:"c5" ~key:D.unit_key ~deps:[c4; c3] ~func:(fun () -> print_endline "c5") () in
  let cluster_1 = G.add_group ~partincr:true ~graph:g ~name:"cluster_1" ~members:[c1; c2; c3; c4; c5] ~deps:[t1] () in

  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[cluster_1; t2] ~func:(fun () -> print_endline "task4 ") () in

  let p = P.create 2 in
  (* print_endline(G.to_dot_with_state g); *)
  P.run ~graph:g ~pool:p ();

  let c6 = G.add_task ~graph:g ~name:"c6" ~key:D.unit_key ~deps:[c2] ~func:(fun () -> print_endline "c6") () in
  let c7 = G.add_task ~graph:g ~name:"c7" ~key:D.unit_key ~deps:[c6] ~func:(fun () -> print_endline "c7") () in
  G.depends_on ~task:c4 ~on:c6;
  G.add_group_members ~group:cluster_1 ~tasks:[ c6; c7 ];
  print_endline (G.to_dot_with_state ~graph:g);
  P.run ~graph:g ~pool:p ~incr:true ();
  (* P.run ~graph:g ~pool:p () *)
  (* P.run ~graph:g ~pool:p ();
  P.run ~graph:g ~pool:p () *)
  print_endline (G.to_dot_with_state ~graph:g) 

(* Group-loop*)  
let scene4 () = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.int_key ~deps:[t1] ~func:(fun () -> print_endline "task2";3) () in
  let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> print_endline "task3") () in

  let c1 = G.add_task ~graph:g ~name:"c1" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "c1") () in
  let c2 = G.add_task ~graph:g ~name:"c2" ~key:D.unit_key ~deps:[c1] ~func:(fun () -> print_endline "c2") () in
  let c3 = G.add_task ~graph:g ~name:"c3" ~key:D.unit_key ~deps:[c2] ~func:(fun () -> print_endline "c3") () in
  let cluster_1 = G.add_group ~partincr:true ~graph:g ~name:"cluster_1" ~members:[c1; c2; c3] ~deps:[t2] () in

  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[] ~func:(fun () -> print_endline "task4") () in

  let cond_1 = G.add_loop ~graph:g ~name:"cond_1" ~yes:cluster_1 ~no:t4 (fun () ->
    print_endline "cond_1";
    let v = G.read ~key:D.int_key ~task:t2  in
    if v = 0 then false
    else begin
      let v' = G.write ~key:D.int_key ~task:t2 ~value:(v-1) in
      true 
    end
  ) in
  let t5 = G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[t4; t3] ~func:(fun () -> print_endline "task5") () in
  print_endline (G.to_dot ~graph:g);
  let p = P.create 2 in
  P.run ~graph:g ~pool:p ();
  
  let c4 = G.add_task ~graph:g ~name:"c4" ~key:D.unit_key ~deps:[c2] ~func:(fun () -> print_endline "c4") () in
  G.depends_on ~task:c3 ~on:c4;
  G.add_group_members ~group:cluster_1 ~tasks:[ c4 ];
  print_endline (G.to_dot_with_state ~graph:g);
  P.run ~graph:g ~pool:p ~incr:true ();
  (* P.run ~graph:g ~pool:p () *)
  print_endline (G.to_dot_with_state ~graph:g)


let scene5 () = 
  let g = G.create_graph () in
  let t1 = G.declare_task ~graph:g ~name:"t1" () in
  let t2 = G.declare_task ~graph:g ~name:"t2" () in
  let t3 = G.declare_task ~graph:g ~name:"t3" () in
  let t4 = G.declare_task ~graph:g ~name:"t34" () in
  G.configure_task ~task:t1 ~key:D.unit_key (fun () -> print_endline "t1");
  G.configure_task ~task:t2 ~key:D.unit_key (fun () -> print_endline "t2");
  G.configure_task ~task:t3 ~key:D.unit_key (fun () -> print_endline "t3");
  G.depends_on ~task:t2 ~on:t1;
  G.depends_on ~task:t3 ~on:t1;
  G.depends_on ~task:t4 ~on:t2;
  G.depends_on ~task:t4 ~on:t3;
  print_endline (G.to_dot ~graph:g);
  print_endline (G.to_dot_with_state ~graph:g)


let scene6 () = 
  let g = G.create_graph () in
  let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> loop 1000000; print_endline "task1") () in
  let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> loop 1000000; print_endline "task2") () in
  let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t2] ~func:(fun () -> loop 2000000; print_endline "task3") () in
  let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[t3] ~func:(fun () -> loop 100000; print_endline "task4") () in
  let p = P.create 2 in
  P.run ~graph:g ~pool:p ();
  P.run ~graph:g ~pool:p ~incr:true ();
  print_endline "";
  let t5 =  G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[t4] ~func:(fun () -> loop 100000; print_endline "task5") () in
  let t6 =  G.add_task ~graph:g ~name:"t6" ~key:D.unit_key ~deps:[t5] ~func:(fun () -> loop 100000; print_endline "task6") () in
  print_endline (G.to_dot_with_state ~graph:g);
  P.run ~graph:g ~pool:p ~incr:true ()
;;

scene4();;