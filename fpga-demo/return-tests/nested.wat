(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (func $helper (param i32) (result i32) (local i32)
    local.get 0
    i32.const 2
    i32.mul
    local.set 1
    block
      loop
        local.get 0
        if
          i32.const 99    ;; Temporary discarded with the rest of this frame.
          local.get 1
          return
        end
        br 1
      end
    end
    i32.const 1)
  (func $start
    i32.const 3           ;; Remains on the caller's stack.
    i32.const 7
    call $helper
    i32.add
    global.set 0
    i32.const 23063
    global.set 1)
  (start $start))
