(* module G = Domainsgraph.Graph
module D = Domainsgraph.Dict
module P = Domainsgraph.Pool *)

(* let parallel_work () =
  let g = G.create_graph () in
  let t1 = G.add_task g "t1" D.int_key [] (fun () -> print_endline "task1"; 5) in
  let t2 = G.add_task g "t2" D.unit_key [t1] (fun () -> 
    let v = G.read ~task:t1 ~key:D.int_key in
    let v_w = G.read  ~task:t1 ~key:D.int_key in
    print_endline ("v: " ^ (string_of_int v));
    print_endline ("v_w: " ^ (string_of_int v_w));
    print_endline "task2") in
  let t3 = G.add_task g "t3" D.unit_key [t1] (fun () -> print_endline "task3") in
  let t4 = G.add_task g "t4" D.unit_key [t2;t3] (fun () -> print_endline "task4") in
  let p = P.create 2 in
  P.run ~graph:g ~pool:p ();

  let v1 = (1,1) in
  let v2 = (1,1) in
  if(Obj.repr(v1) = Obj.repr(v2)) then print_endline "y"
  else print_endline "n" 
  

let () = parallel_work()  *)

open Domainsgraph
open Domainsgraph.Dict

let () = 
  let g = Graph.create_graph () in

  (* create a group*)
  let m1 =
    Graph.add_task ~graph:g ~name:"M1" ~key:Dict.int_key ~deps:[]
      ~func:(fun () -> 42)
      ()
  in
          
  let m2 =
    Graph.add_task ~graph:g ~name:"M2" ~key:Dict.int_key ~deps:[m1]
      ~func:(fun () ->
        let v = Graph.read ~task:m1 ~key:Dict.int_key in
        v + 1)
      ()
  in
          
  let m3 =
    Graph.add_task ~graph:g ~name:"M3" ~key:Dict.int_key ~deps:[m1]
      ~func:(fun () ->
        let v = Graph.read ~task:m1 ~key:Dict.int_key in
        v - 1)
      ()
  in

  let group =
    Graph.add_group ~graph:g ~name:"Group" ~partincr:false ~members:[m1; m2; m3]
      ~deps:[] ()
  in

  (* create a branch*)
  let yes =
    Graph.add_task ~graph:g ~name:"Yes" ~key:Dict.string_key ~deps:[]
      ~func:(fun () -> "yes")
      ()
  in
          
  let no =
    Graph.add_task ~graph:g ~name:"No" ~key:Dict.string_key ~deps:[]
      ~func:(fun () -> "no")
      ()
  in

  let init =
    Graph.add_task ~graph:g ~name:"Init" ~key:int_key ~deps:[]
      ~func:(fun () -> 10)
      ()
  in

  let branch =
    Graph.add_branch ~graph:g ~name:"Branch" ~deps:[ init ] ~on_false:no ~on_true:yes
      (fun () ->
        match Graph.read ~key:int_key ~task:init with
        | 0 -> true
        | _ -> false)
  in

  let p = Pool.create 2 in
  Pool.run ~pool:p ~graph:g ~incr:false ();

 print_endline (Graph.to_dot_with_state ~graph:g)