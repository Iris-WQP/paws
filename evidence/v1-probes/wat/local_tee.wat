(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (memory 1) 
  (func $start (local i32)
    i32.const 43 local.tee 0 drop local.get 0
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start)
)
