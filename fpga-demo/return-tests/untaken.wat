(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (func $helper (param i32) (result i32)
    local.get 0
    if
      i32.const 99
      return
    end
    i32.const 23)
  (func $start
    i32.const 0
    call $helper
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start))
