(module
  (type $unary (func (param i32) (result i32)))
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (func $identity (type $unary) local.get 0)
  ;; Together with the start function, fill the first eight function indices.
  (func) (func) (func) (func) (func) (func)
  (func $start
    i32.const 6
    i32.const 12
    call $helper
    i32.add
    global.set 0
    i32.const 23063
    global.set 1)
  ;; Function 8 is in the next fetch window and reuses type 0.
  (func $helper (type $unary)
    local.get 0 i32.const 1 i32.add return i32.const 99)
  (start $start))
