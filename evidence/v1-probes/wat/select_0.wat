(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (memory 1) 
  (func $start
    i32.const 21 i32.const 38 i32.const 0 select
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start)
)
