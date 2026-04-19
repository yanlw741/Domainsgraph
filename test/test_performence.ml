open Domainslib

module G = Domainsgraph.Graph
module D = Domainsgraph.Dict
module P = Domainsgraph.Pool

let rec loop n =
  match n with
  | 0 -> ()
  | _ -> loop(n-1)  


let runG () = 
    let g = G.create_graph () in
    let t1 = G.add_task ~graph:g ~name:"t1" ~key:D.unit_key ~deps:[] ~func:(fun () -> loop 10000; print_endline "task1") () in
    let t2 = G.add_task ~graph:g ~name:"t2" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> loop 1000000; print_endline "task2") () in
    let t3 = G.add_task ~graph:g ~name:"t3" ~key:D.unit_key ~deps:[t2] ~func:(fun () -> loop 2000000000; print_endline "task3") () in
    let t4 = G.add_task ~graph:g ~name:"t4" ~key:D.unit_key ~deps:[t3] ~func:(fun () -> loop 1000000; print_endline "task4") () in
    let t5 = G.add_task ~graph:g ~name:"t5" ~key:D.unit_key ~deps:[t1] ~func:(fun () -> loop 1000; print_endline "task5") () in
    let t6 = G.add_task ~graph:g ~name:"t6" ~key:D.unit_key ~deps:[t5] ~func:(fun () -> loop 100000; print_endline "task6") () in
    let t7 = G.add_task ~graph:g ~name:"t7" ~key:D.unit_key ~deps:[t4; t6] ~func:(fun () -> loop 1000; print_endline "task7") () in
    let p = P.create 2 in    
    (* print_endline (G.to_dot g) *)
    P.run ~graph:g ~pool:p ()
    (* let t8 = G.add_task g "t8" D.unit_key [t5] (fun () -> loop 1000; print_endline "task8") in
    G.depends_on ~task:t6 ~on:t8;
    P.run ~graph:g ~pool:p ~incr:true () *)


let runL () =
    let pool = Task.setup_pool ~num_domains:2 () in
    let func () = 
      let task1 = Task.async pool (fun () -> loop 10000; print_endline"task1" ) in
      let task2 = Task.async pool (fun () -> Task.await pool task1 ;loop 1000000; print_endline "task2" ) in
      let task3 = Task.async pool (fun () -> Task.await pool task2 ; loop 2000000000;  print_endline "task3" ) in
      let task4 = Task.async pool (fun () -> Task.await pool task3 ; loop 1000000; print_endline "task4" ) in
      let task5 = Task.async pool (fun () -> Task.await pool task1 ; loop 1000 ; print_endline "task5" )in
      let task6 = Task.async pool (fun () ->Task.await pool task5 ; loop 100000; print_endline "task6") in
      let task7 = Task.async pool (fun () ->Task.await pool task4 ; Task.await pool task6 ; loop 1000; print_endline "task7") in
      Task.await pool task4
    in
    Task.run pool (fun () -> func());
    let func () = 
      let task1 = Task.async pool (fun () -> loop 10000; print_endline"task1" ) in
      let task2 = Task.async pool (fun () -> Task.await pool task1 ;loop 1000000; print_endline "task2" ) in
      let task3 = Task.async pool (fun () -> Task.await pool task2 ; loop 2000000000;  print_endline "task3" ) in
      let task4 = Task.async pool (fun () -> Task.await pool task3 ; loop 1000000; print_endline "task4" ) in
      let task5 = Task.async pool (fun () -> Task.await pool task1 ; loop 1000 ; print_endline "task5" )in
      let task8 = Task.async pool (fun () -> Task.await pool task5 ; loop 1000 ; print_endline "task5" )in
      let task6 = Task.async pool (fun () ->Task.await pool task5 ; Task.await pool task8 ; loop 100000; print_endline "task6") in
      let task7 = Task.async pool (fun () ->Task.await pool task4 ; Task.await pool task6 ; loop 1000; print_endline "task7") in
      Task.await pool task4
    in
    Task.run pool (fun () -> func())  

let () = 
    for iter = 1 to 10 do
        Printf.printf "Interation: %d\n%!" iter;
        runL ()
    done
    
    