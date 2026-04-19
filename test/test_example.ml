open Domainsgraph

let main () = 
  (* 注册类型键 *)
  let int_key = Dict.add 42 string_of_int in
  let str_key = Dict.add "hello" (fun s -> s) in
  let bool_key = Dict.add true (fun s -> if s then "y" else "n") in

  (* key 自包含 default/to_string，不需要全局 registry *)
  let _x0 = Dict.default int_key in
  let _y0 = Dict.default str_key in

  (* 创建任务图 *)
  let graph = Graph.create_graph ~name:"demo" () in

  (* 定义任务 *)
  let task1 = Graph.add_task ~graph ~name:"A" ~key:int_key ~deps:[] ~func:(fun () -> 44) () in
  let task2 = Graph.add_task ~graph ~name:"B" ~key:int_key ~deps:[] ~func:(fun () -> 
    print_endline "B";
    let x = Graph.read ~task:task1 ~key:int_key in (x + 1) ) () in

  (* 构建条件分支 *)
  let condition_task = Graph.add_task ~graph ~name:"Cond" ~key:bool_key ~deps:[] ~func:(fun () -> true) () in
  let branch_task =
    Graph.add_branch ~graph ~name:"Branch" ~deps:[ condition_task ]
      ~on_false:task1 ~on_true:task2
      (fun () -> Graph.read ~task:condition_task ~key:bool_key)
  in

  (* 数据流操作 *)
  let task3 = Graph.add_task ~graph ~name:"C" ~key:Dict.int_key ~deps:[task2] ~func:(fun () -> 
    Graph.write ~task:task1 ~value:100 ~key:int_key;
    Graph.read ~task:task2 ~key:int_key (* 43 *)  ) () in

  (* 初始化线程池 *)
  let pool = Pool.create 4 in
  
  (* 执行任务图 *)
  (* Pool.run ~graph ~pool (); *)
  Pool.pause_run ~graph ~pool ~task:condition_task;
  print_endline (Graph.to_dot_with_state ~graph);
  Pool.continue_run ~pool ~task:branch_task;
  print_endline (Graph.to_dot_with_state ~graph)
  (* Pool.resume_run ~pool; *)
(*   
  (* 输出任务图 *)
  let dot_content = Graph.to_dot ~graph in
  (* 写入文件 *)
  let oc = open_out "graph.dot" in
  output_string oc dot_content;
  close_out oc; *)
(* 
  (* 查看状态 *)
  let status = Graph.to_dot_with_state ~graph in
  (* 写入文件 *)
  print_endline status *)


let () = main()