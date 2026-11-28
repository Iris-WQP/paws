(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (func $factor (param i32) (result i32)
    local.get 0
    i32.eqz
    if
      i32.const 1
      return
    end
    local.get 0
    local.get 0
    i32.const 1
    i32.sub
    call $factor
    i32.mul
    return
    i32.const 99)
  (func $start
    i32.const 5
    call $factor
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start))
