(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (func $helper (param i32)
    local.get 0
    global.set 0
    i32.const 88         ;; A void return discards even a nonempty stack.
    return
    i32.const 97
    global.set 0)
  (func $start
    i32.const 3
    i32.const 12
    call $helper
    global.get 0
    i32.add
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start))
