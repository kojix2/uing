require "./control"

module UIng
  class Group < Control
    block_constructor

    def initialize(title : String, margined : Bool = false)
      @ref_ptr = LibUI.new_group(title)
      self.margined = true if margined
      register_control
    end

    def delete(child : Control)
      unless self.child.same?(child)
        raise "Group does not contain child"
      end
      self.child = nil
    end

    def title : String?
      str_ptr = LibUI.group_title(ref_ptr)
      UIng.string_from_pointer(str_ptr)
    end

    def title=(title : String) : Nil
      LibUI.group_set_title(ref_ptr, title)
    end

    def child=(control : Control?) : Nil
      check_available
      control.try &.check_can_move(self)
      set_native_child(control)
    end

    # Returns the attached child, or nil when empty or pending destruction.
    def child : Control?
      ptr = ref_ptr? || return
      ControlRegistry.lookup(LibUI.group_child(ptr))
    end

    def child(&block : -> Control)
      control = block.call
      self.child = control
    end

    protected def set_native_child(control : Control?) : Nil
      child = control ? UIng.to_control(control) : Pointer(LibUI::Control).null
      LibUI.group_set_child(ref_ptr, child)
    end

    # Aliases for `child=` and `child { ... }`.
    def set_child(control) : Nil
      self.child = control
    end

    def set_child(&block : -> Control)
      child(&block)
    end

    def margined? : Bool
      LibUI.group_margined(ref_ptr) != 0
    end

    def margined=(margined : Bool) : Nil
      LibUI.group_set_margined(ref_ptr, margined ? 1 : 0)
    end

    def to_unsafe
      ref_ptr
    end
  end
end
