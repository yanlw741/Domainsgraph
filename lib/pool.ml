open Graph

type message =
| Task of Graph.task
| Element of Graph.task * Graph.Group.t * Graph.Element.t
| Quit

type task_chan = message Multi_channel.t

type pool_status = Willing | Paused | Incr

type pool_data = {
  domains : unit Domain.t array;
  task_chan : task_chan;
  status : pool_status ref;
  (* When [Some r], a run is active and [r] counts the number of outstanding
     work items in flight (enqueued or currently executing). *)
  remaining : int Atomic.t option Atomic.t;
}

type t = pool_data option Atomic.t

type enqueue = message -> unit

let make_enqueue (task_chan : task_chan) (remaining_ref : int Atomic.t option Atomic.t) : enqueue
    =
 fun msg ->
  match Atomic.get remaining_ref with
  | None -> Multi_channel.send task_chan msg
  | Some r ->
      Atomic.incr r;
      Multi_channel.send task_chan msg
  
let set_task_state (t: Graph.task) =
  let state = Graph.get_state t in
  match state with 
  | Done ->
      List.iter (fun s -> Graph.task_unfinished_incr s) (Graph.task_successors t)
  | Ready -> Graph.set_state t Done
  | _ -> ()
       
let rec execute_task_sequent (t:Graph.task) = 
  match Graph.task_successors t with
  | [next] when List.length (Graph.task_dependents next) = 1 -> 
      (match Graph.task_behavior next, Graph.task_view next with
      | Execute, `Element next_e ->
          Graph.element_run next_e;
          set_task_state next;
          execute_task_sequent next
      | _ -> t)
  | _ -> t

let propagate_successors t (enqueue : enqueue) =
  List.iter
    (fun succ ->
      let prev = Graph.task_unfinished_fetch_and_add succ (-1) in
      if prev = 1 then enqueue (Task succ))
    (Graph.task_successors t)

(** Schedule group members with zero unsatisfied in-group dependencies.

    [prime_element] runs before counting dependents (e.g. set [Ready] or adjust
    incremental [Stale]) so each branch of incremental group entry can differ. *)
let enqueue_group_ready_elements ~(enqueue : enqueue) t g
    ~(prime_element : Graph.Element.t -> unit) =
  let elements = Graph.group_elements g in
  Graph.group_unfinished_set g (List.length elements);
  elements
  |> List.filter_map (fun (e : Graph.Element.t) ->
      prime_element e;
      let l = List.length (Graph.element_dependents e) in
      Graph.element_unfinished_set e l;
      if l = 0 then Some e else None)
  |> List.iter (fun e -> enqueue (Element (t, g, e)))

(** Decision tasks store successors as [[on_false; on_true]] (see {!Graph.add_branch}). *)
let pick_branch_target (t : Graph.task) =
  match Graph.task_successors t with
  | [ on_false; on_true ] ->
      if Graph.read ~task:t ~key:Dict.bool_key then on_true else on_false
  | _ -> raise (Error.E Error.Invalid_precedence)

let spread_state_incr (t: Graph.task) = 
  List.iter (fun s -> 
    let s_state = Graph.get_state s in
    match s_state with
    | Fresh | Stale | Incoming -> ()
    | Done -> Graph.set_state s Stale
    | Ready -> Graph.set_state s Incoming
  ) (Graph.task_successors t)      

let set_task_state_incr (t: Graph.task) (p : bool) =
  let state = Graph.get_state t in
  match state with
  | Incoming | Stale  ->
    Graph.set_state t Fresh;
    if p then spread_state_incr t
  | Fresh ->
    List.iter (fun s -> Graph.task_unfinished_incr s) (Graph.task_successors t)
  | _ -> ()

let do_func_incr (e:Graph.Element.t) (partincr: bool) =
  match Graph.element_state_get e with
  | Done -> false
  | Stale | Incoming -> 
    if partincr then 
      let m1 = Graph.get_element_meta e in 
      Graph.element_run e;
      let m2 = Graph.get_element_meta e in
      (* 计算结果和之前不一致时，状态传播 *)
      not (Graph.equal_meta m1 m2)
    else begin
      Graph.element_run e;
      true 
    end  
  | Fresh | Ready -> 
    Graph.element_run e;
    false
  

let rec execute_task_sequent_incr t =
  match Graph.task_successors t with
  | [next] when List.length (Graph.task_dependents next) = 1 -> 
      (match Graph.task_behavior next, Graph.task_view next with
       | Execute, `Element next_e ->
        let p = do_func_incr next_e (Graph.task_partincr next) in
        set_task_state_incr next p;          
        execute_task_sequent_incr next
       | _ -> t)
  | _ -> t       

  
let execute_task_willing (t:Graph.task) (e:Graph.Element.t) (enqueue: enqueue) =
  Graph.element_run e;
  set_task_state t;
  let t = execute_task_sequent t in
  propagate_successors t enqueue

let execute_task_incr (t:Graph.task) (e:Graph.Element.t) (enqueue: enqueue) =
  let p = do_func_incr e (Graph.task_partincr t) in
  set_task_state_incr t p; 
  let t = execute_task_sequent_incr t in
  propagate_successors t enqueue

let execute_decision_willing (t:Graph.task) (e:Graph.Element.t) (enqueue: enqueue) =
  Graph.element_run e;
  Graph.set_state t Done;
  enqueue (Task (pick_branch_target t))

let execute_decision_incr (t:Graph.task) (e:Graph.Element.t) (enqueue: enqueue) =
  let p = do_func_incr e false in
  set_task_state_incr t p;
  (* Loop bodies may adjust successor counters via control flow. *)
  enqueue (Task (pick_branch_target t))


let execute_group_willing (t:Graph.task) (g:Graph.Group.t) (enqueue: enqueue) =
  enqueue_group_ready_elements ~enqueue t g ~prime_element:(fun e ->
      Graph.element_state_set e Ready)

let execute_group_incr (t:Graph.task) (g:Graph.Group.t) (enqueue: enqueue) =
  match Graph.group_state_get g with
  | Done -> 
    List.iter
      (fun (successor : Graph.task) ->
        let previous_value = Graph.task_unfinished_fetch_and_add successor (-1) in
        if previous_value = 1 then enqueue (Task successor))
      (Graph.task_successors t)
  
  | Incoming | Ready  ->  
    enqueue_group_ready_elements ~enqueue t g ~prime_element:(fun _ -> ())

  | Stale ->
    enqueue_group_ready_elements ~enqueue t g ~prime_element:(fun e ->
        Graph.element_state_set e Ready)

  | Fresh ->
    enqueue_group_ready_elements ~enqueue t g ~prime_element:(fun e ->
        if Graph.task_partincr t then (
          if Graph.element_state_get e = Fresh then Graph.element_state_set e Stale
        ) else
          Graph.element_state_set e Ready)

let rec execute_element_sequent (g:Graph.Group.t) (e:Graph.Element.t) = 
  if List.length (Graph.element_successors e) = 1 then 
  begin
    let next_e = List.hd (Graph.element_successors e) in
    if List.length (Graph.element_dependents next_e) > 1 then e
    else begin
      Graph.element_run next_e; 
      Graph.element_state_set next_e Done;
      Graph.group_unfinished_decr g;
      execute_element_sequent g next_e
    end
  end
  else e

let set_element_state_incr (e:Graph.Element.t) (p:bool)=
  match Graph.element_state_get e with
  | Stale | Incoming -> 
    Graph.element_state_set e Fresh;
    if p then
      List.iter
        (fun (se : Graph.Element.t) -> Graph.element_state_set se Stale)
        (Graph.element_successors e)
  | Ready ->
    Graph.element_state_set e Fresh
  | _ -> ()

let rec execute_element_sequent_incr (g:Graph.Group.t) (e:Graph.Element.t) (partincr:bool) (p:bool) = 
  match Graph.element_successors e with
  | [next_e] when List.length (Graph.element_dependents next_e) = 1 ->
      let p' = do_func_incr next_e partincr in
      set_element_state_incr next_e p';
      Graph.group_unfinished_decr g;
      execute_element_sequent_incr g next_e partincr p'
  | _ -> (e,p)
     
let execute_element_willing (t:Graph.task) (g:Graph.Group.t) (e:Graph.Element.t) (enqueue: enqueue) =
  Graph.element_run e;
  Graph.element_state_set e Done;
  let e = execute_element_sequent g e in
  List.iter (fun (successor:Graph.Element.t) ->
    let previous_value = Graph.element_unfinished_fetch_and_add successor (-1) in
    if previous_value = 1 then enqueue (Element (t, g, successor))       
  ) (Graph.element_successors e);

  let previous_gvalue = Graph.group_unfinished_fetch_and_add g (-1) in
  if previous_gvalue = 1 then begin
    set_task_state t;
    List.iter (fun (successor:Graph.task) -> 
      let previous_tvalue = Graph.task_unfinished_fetch_and_add successor (-1) in
      if previous_tvalue = 1 then  
        enqueue (Task successor)
    ) (Graph.task_successors t)
  end

let execute_element_incr (t:Graph.task) (g:Graph.Group.t) (e:Graph.Element.t) (enqueue: enqueue) =
  (* 子任务不需要定义partincr，其partincr继承group partincr *)
  let p = do_func_incr e (Graph.task_partincr t) in
  set_element_state_incr e p; 
  let e, p' = execute_element_sequent_incr g e (Graph.task_partincr t) p in
  List.iter (fun (successor:Graph.Element.t) ->
    let previous_value = Graph.element_unfinished_fetch_and_add successor (-1) in
    if previous_value = 1 then enqueue (Element (t, g, successor))       
  ) (Graph.element_successors e);

  let previous_gvalue = Graph.group_unfinished_fetch_and_add g (-1) in
  if previous_gvalue = 1 then begin
    set_task_state_incr t p';
    List.iter (fun (successor:Graph.task) -> 
      let previous_tvalue = Graph.task_unfinished_fetch_and_add successor (-1) in
      if previous_tvalue = 1 then
        enqueue (Task successor)
    ) (Graph.task_successors t)
  end

(* let rec worker task_chan pool_status = 
  match Multi_channel.recv task_chan with
  | Task t -> 
    (match t.tnode with
      | Element e -> (match t.behavior with
        | Decision -> execute_decision t e task_chan
        | _ -> execute_task t e task_chan pool_status)
      | Group g -> execute_group t g task_chan 
    );
    worker task_chan
  | Element (t, g, e) ->
    execute_element t g e task_chan;
    worker task_chan    
  | Quit -> Multi_channel.clear_local_state task_chan *)

let dispatch_task_willing (t : Graph.task) (enqueue : enqueue) =
  match Graph.task_view t with
  | `Element e ->
      begin match Graph.task_behavior t with
      | Decision -> execute_decision_willing t e enqueue
      | Execute | Branch -> execute_task_willing t e enqueue
      | Member -> ()
      end
  | `Group g -> execute_group_willing t g enqueue

let dispatch_task_incr (t : Graph.task) (enqueue : enqueue) =
  match Graph.task_view t with
  | `Element e ->
      begin match Graph.task_behavior t with
      | Decision -> execute_decision_incr t e enqueue
      | Execute | Branch -> execute_task_incr t e enqueue
      | Member -> ()
      end
  | `Group g -> execute_group_incr t g enqueue

let dispatch_element_willing (t : Graph.task) (g : Graph.Group.t) (e : Graph.Element.t)
    (enqueue : enqueue) =
  execute_element_willing t g e enqueue

let dispatch_element_incr (t : Graph.task) (g : Graph.Group.t) (e : Graph.Element.t)
    (enqueue : enqueue) =
  execute_element_incr t g e enqueue

let decr_remaining (remaining_ref : int Atomic.t option Atomic.t) =
  match Atomic.get remaining_ref with
  | None -> ()
  | Some r -> ignore (Atomic.fetch_and_add r (-1) : int)

let rec worker task_chan status remaining_ref =
  let enqueue = make_enqueue task_chan remaining_ref in
  let msg = Multi_channel.recv task_chan in
  begin
    match !status, msg with
    | Willing, Task t ->
        dispatch_task_willing t enqueue
    | Willing, Element (t, g, e) ->
        dispatch_element_willing t g e enqueue
    | Incr, Task t ->
        dispatch_task_incr t enqueue
    | Incr, Element (t, g, e) ->
        dispatch_element_incr t g e enqueue
    | Paused, (Task _ as m) ->
        enqueue m
    | Paused, (Element _ as m) ->
        enqueue m
    | _, Quit ->
        Multi_channel.clear_local_state task_chan;
        raise Exit
  end;
  decr_remaining remaining_ref;
  worker task_chan status remaining_ref
  

let get_pool_data p =
  match Atomic.get p with
  | None -> raise (Error.E Error.Pool_torn_down)
  | Some p -> p 
    

let create num_domains =
  if num_domains < 0 then
    raise (Error.E Error.Invalid_num_domains)
  else
  let task_chan = Multi_channel.make (num_domains+1) in
  let status = ref Willing in 
  let remaining = Atomic.make None in
  let domains =
    Array.init num_domains (fun _ -> Domain.spawn (fun () -> worker task_chan status remaining))
  in
  let p : t = Atomic.make (Some {domains; task_chan; status; remaining}) in
  p   

let destroy pool =
  let pd = get_pool_data pool in
  for _i=1 to Array.length pd.domains do
    Multi_channel.send pd.task_chan Quit
  done;
  Multi_channel.clear_local_state pd.task_chan;
  Array.iter Domain.join pd.domains;
  Atomic.set pool None    

let clean_dependency task =
  match Graph.task_view task with
  | `Element _ -> ()
  | `Group _ -> ()

let reset_tasks_willing tasks (enqueue: enqueue) status = 
  status := Willing;
  tasks
  |> List.filter_map (fun task ->
    Graph.set_state task Ready;
    match Graph.task_behavior task with
    | Execute | Decision ->
        let l = List.length (Graph.task_dependents task) in
        Graph.task_unfinished_set task l;
        clean_dependency task;
        if l = 0 then Some task else None
    | Branch ->
        clean_dependency task; None
    | _ -> None)
  |> List.iter (fun task -> enqueue (Task task))  


let reset_tasks_incr tasks (enqueue: enqueue) status = 
  status := Incr;
  tasks
  |> List.iter (fun task ->
      let new_state = match Graph.get_state task with
        | Ready -> Incoming
        | _ -> Done
      in
      Graph.set_state task new_state
    );

  tasks
  |> List.filter_map (fun task ->
      match Graph.task_behavior task with
      | Execute | Decision ->
          let l = List.length (Graph.task_dependents task) in
          Graph.task_unfinished_set task l;
          clean_dependency task;
          if l = 0 then Some task else None
      | Branch ->
          clean_dependency task;
          None
      | _ -> None
    )
  |> List.iter (fun task ->
      enqueue (Task task))

  
(** Drive the main thread until workers block on an empty queue ([Exit]). *)
let run ?(incr=false) ~graph ~pool () =  
  let pd = get_pool_data pool in
  let task_chan = pd.task_chan in
  let status = pd.status in 
  Atomic.set pd.remaining None;
  let enqueue = make_enqueue task_chan pd.remaining in
  let n = Array.length pd.domains in
  
  let tasks = Graph.tasks graph in
  if not incr then
    reset_tasks_willing tasks enqueue status
  else 
    reset_tasks_incr tasks enqueue status;
      
  let rec loop () =
    begin
      try 
        match Multi_channel.recv_poll task_chan with
        | Task t -> 
          (match !status with
          | Willing -> dispatch_task_willing t enqueue
          | Incr -> dispatch_task_incr t enqueue
          | Paused -> enqueue (Task t));
          loop()
        | Element (t, g, e) ->
          (match !status with
          | Willing -> dispatch_element_willing t g e enqueue
          | Incr -> dispatch_element_incr t g e enqueue
          | Paused -> enqueue (Element (t, g, e)));
          loop()
        | Quit -> raise (Error.E Error.Pool_active)
      with Exit -> 
        if Multi_channel.get_waiters_length task_chan = n then ()
        else begin
          Domain.cpu_relax ();
          loop()
        end
    end
  in        
  loop ()

let pause_run ~graph ~pool ~task = 
  let pd = get_pool_data pool in
  let task_chan = pd.task_chan in
  let status = pd.status in 
  let n = Array.length pd.domains in

  let enqueue = make_enqueue task_chan pd.remaining in
  reset_tasks_willing (Graph.tasks graph) enqueue status;
  let rec loop () =
    match Graph.get_state task with
    | Done | Fresh -> 
      status := Paused;
      print_endline "paused"
    | _ ->
      begin
        try 
          let pool_status = !status in
          match Multi_channel.recv_poll task_chan with
          | Task t -> 
            (match pool_status with
            | Willing -> dispatch_task_willing t enqueue
            | Incr -> dispatch_task_incr t enqueue
            | Paused -> enqueue (Task t));
          | Element (t, g, e) ->
            (match pool_status with
            | Willing -> dispatch_element_willing t g e enqueue
            | Incr -> dispatch_element_incr t g e enqueue
            | Paused -> enqueue (Element (t, g, e)));
          | Quit -> raise (Error.E Error.Pool_active)
        with Exit -> 
          if Multi_channel.get_waiters_length task_chan = n then begin
            (* print_endline "completed"  *) ()
          end
          else begin
            Domain.cpu_relax ()
          end
      end;
      loop()
  in loop()

let continue_run ~pool ~task = 
  let pd = get_pool_data pool in
  let task_chan = pd.task_chan in
  let status = pd.status in 
  let n = Array.length pd.domains in

  let enqueue = make_enqueue task_chan pd.remaining in
  status := Willing;
  let rec loop () =
    match Graph.get_state task with
    | Done | Fresh -> 
      status := Paused;
      print_endline "paused"
    | _ ->
      begin
        try 
          let pool_status = !status in 
          match Multi_channel.recv_poll task_chan with
          | Task t -> 
            (match pool_status with
            | Willing -> dispatch_task_willing t enqueue
            | Incr -> dispatch_task_incr t enqueue
            | Paused -> enqueue (Task t));
          | Element (t, g, e) ->
            (match pool_status with
            | Willing -> dispatch_element_willing t g e enqueue
            | Incr -> dispatch_element_incr t g e enqueue
            | Paused -> enqueue (Element (t, g, e)));
          | Quit -> raise (Error.E Error.Pool_active)
        with Exit -> 
          if Multi_channel.get_waiters_length task_chan = n then begin
            (* print_endline "completed"  *) ()
          end
          else begin
            Domain.cpu_relax ()
          end
      end;
      loop()
  in loop()

let resume_run ~pool = 
  let pd = get_pool_data pool in
  let task_chan = pd.task_chan in
  let status = pd.status in 
  let n = Array.length pd.domains in  

  let enqueue = make_enqueue task_chan pd.remaining in
  status := Willing;
  let rec loop () =
    begin
      try 
        let pool_status = !status in
        match Multi_channel.recv_poll task_chan with
        | Task t -> 
          (match pool_status with
          | Willing -> dispatch_task_willing t enqueue
          | Incr -> dispatch_task_incr t enqueue
          | Paused -> enqueue (Task t));
          loop()
        | Element (t, g, e) ->
          (match pool_status with
          | Willing -> dispatch_element_willing t g e enqueue
          | Incr -> dispatch_element_incr t g e enqueue
          | Paused -> enqueue (Element (t, g, e)));
          loop()
        | Quit -> raise (Error.E Error.Pool_active)

      with Exit -> 
        if Multi_channel.get_waiters_length task_chan = n then begin
          (* print_endline "completed"  *) ()
        end
        else begin
          Domain.cpu_relax ();
          loop()
        end
    end
  in
  loop()

