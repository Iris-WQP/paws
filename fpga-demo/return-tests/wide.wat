(module
  (global (export "result") (mut i64) (i64.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (global i64 (i64.const 1))
  (global i64 (i64.const 40))
  (func $wide (result i64)
    global.get 2
    global.get 3
    i64.shl
    return
    global.get 3)
  (func $start
    call $wide
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start))
