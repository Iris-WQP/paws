(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (memory 1)
  (func $helper (param i32) (result i32) local.get 0 i32.const 5 i32.add return i32.const 0)
  (func $start
    i32.const 13 call $helper
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start)
)
