(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (func $start
    i32.const 41
    global.set 0
    i32.const 23063
    global.set 1
    block
      loop
        i32.const 101
        return
      end
    end
    i32.const 99
    global.set 0)
  (start $start))
