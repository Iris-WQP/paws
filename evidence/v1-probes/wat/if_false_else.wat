(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (memory 1) 
  (func $start
    i32.const 0 if (result i32) i32.const 71 else i32.const 17 end
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start)
)
