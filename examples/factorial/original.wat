(module
  (type (;0;) (func (param i32) (result i32)))
  (type (;1;) (func))
  (func (;0;) (type 0)
    local.get 0
    i32.eqz
    if (result i32)
      i32.const 1
    else
      local.get 0
      local.get 0
      i32.const 1
      i32.sub
      call 0
      i32.mul
    end
  )
  (global (mut i32) (i32.const 0))
  (global (mut i32) (i32.const 0))
  (export "factor" (func 0))
  (export "__paws_result" (global 0))
  (export "__paws_done" (global 1))
  ;; The start function publishes the result and a separate completion marker.
  (func (type 1)
    i32.const 5
    call 0
    global.set 0
    i32.const 23063
    global.set 1)
  (start 1)
)
