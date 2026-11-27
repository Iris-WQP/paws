(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (memory 1) 
  (func $start
    block i32.const 11 global.set 0 i32.const 0 br_if 0 i32.const 17 global.set 0 end global.get 0
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start)
)
