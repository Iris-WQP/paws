(module
  (type (;0;) (func (result i32)))
  (type (;1;) (func (param i32) (result i32)))
  (type (;2;) (func))
  (memory (;0;) 1 1)
  (global (;0;) (mut i32) (i32.const 0))
  (global (;1;) (mut i32) (i32.const 4096))
  (global (;2;) (mut i32) (i32.const 0))
  (global (;3;) (mut i32) (i32.const 0))
  (func (;0;) (type 0)
    global.get 0
    i32.load offset=4 align=4
    i32.eqz
    if (result i32)
      i32.const 1
    else
      global.get 0
      i32.load offset=4 align=4
      global.get 0
      i32.load offset=4 align=4
      i32.const 1
      i32.sub
      global.set 2
      global.get 0
      global.get 2
      i32.store offset=12 align=4
      global.set 2
      global.get 0
      global.get 2
      i32.store offset=8 align=4
      global.get 1
      i32.const 16
      i32.add
      i32.const 64512
      i32.gt_u
      if
        unreachable
      end
      global.get 1
      global.get 0
      i32.store offset=0 align=4
      global.get 1
      global.get 0
      i32.load offset=12 align=4
      i32.store offset=4 align=4
      global.get 1
      global.get 1
      i32.const 16
      i32.add
      global.set 1
      global.set 0
      call 0
      global.set 3
      global.get 0
      i32.load offset=8 align=4
      global.get 3
      i32.mul
    end
    global.set 3
    global.get 0
    global.set 1
    global.get 0
    i32.load offset=0 align=4
    global.set 0
    global.get 3
  )
  (func (;1;) (type 1)
    i32.const 0
    global.set 0
    i32.const 4096
    global.set 1
    global.get 1
    i32.const 16
    i32.add
    i32.const 64512
    i32.gt_u
    if
      unreachable
    end
    global.get 1
    global.get 0
    i32.store offset=0 align=4
    global.get 1
    local.get 0
    i32.store offset=4 align=4
    global.get 1
    global.get 1
    i32.const 16
    i32.add
    global.set 1
    global.set 0
    call 0
  )
  (global (mut i32) (i32.const 0))
  (global (mut i32) (i32.const 0))
  (export "factor" (func 1))
  (export "__paws_result" (global 4))
  (export "__paws_done" (global 5))
  ;; The start function publishes the result and a separate completion marker.
  (func (type 2)
    i32.const 5
    call 1
    global.set 4
    i32.const 23063
    global.set 5)
  (start 2)
)
