(module
  (global (export "result") (mut i32) (i32.const 0))
  (global (export "done") (mut i32) (i32.const 0))
  (memory 1)
  (func $helper (result f32)
    i32.const 32 f32.load return
    i32.const 36 f32.load)
  (func $start
    i32.const 32 i32.const 0xbf800000 i32.store
    i32.const 36 call $helper f32.store
    i32.const 36 i32.load global.set 0
    i32.const 23063 global.set 1)
  (start $start))
