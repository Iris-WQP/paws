(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (memory 1) 
  (func $start
    i32.const 0 global.set 0 loop global.get 0 i32.const 1 i32.add global.set 0 global.get 0 i32.const 3 i32.lt_u br_if 0 end global.get 0
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start)
)
