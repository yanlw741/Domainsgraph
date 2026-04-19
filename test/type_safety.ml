open Domainsgraph

let main() = 

  let g = Graph.create_graph () in

  let t1 = Graph.add_task ~graph:g ~name:"t1" ~key:Dict.int_key ~deps:[] ~func:(fun () -> 42) () in
  let t2 = Graph.add_task ~graph:g ~name:"t2" ~key:Dict.string_key ~deps:[t1] ~func:(fun () ->
    let s = Graph.read ~task:t1 ~key:Dict.string_key in  (* ❌ 类型不匹配 *)
     s ^ "!") () in
  
  let p = Pool.create 4 in 
  Pool.run ~graph:g ~pool:p ()
  
let () = main()  
