require "./control"

module UIng
  class Form < Control
    block_constructor

    def initialize(padded : Bool = false)
      @ref_ptr = LibUI.new_form
      self.padded = true if padded
      register_control
    end

    # Returns the child at a zero-based index, or nil if unavailable.
    # Hidden children keep their positions.
    def child_at(index : Int32) : Control?
      ptr = ref_ptr? || return
      ControlRegistry.lookup(LibUI.form_child_at(ptr, index))
    end

    def delete(child : Control)
      if index = (0...num_children).find { |i| child_at(i).same?(child) }
        delete(index)
      else
        raise "Form does not contain child"
      end
    end

    def append(label : String, control, stretchy : Bool = false) : Nil
      control.check_can_move(self)
      LibUI.form_append(ref_ptr, label, UIng.to_control(control), stretchy)
    end

    # For DSL style
    def append(label : String, stretchy : Bool = false, &block : -> Control) : Nil
      control = block.call
      append(label, control, stretchy)
    end

    def num_children : Int32
      LibUI.form_num_children(ref_ptr)
    end

    def delete(index : Int32) : Nil
      if index < 0 || index >= num_children
        raise IndexError.new("Index out of bounds")
      end

      delete_native_child(index)
    end

    protected def delete_native_child(index : Int32) : Nil
      LibUI.form_delete(ref_ptr, index)
    end

    def padded? : Bool
      LibUI.form_padded(ref_ptr) != 0
    end

    def padded=(padded : Bool) : Nil
      LibUI.form_set_padded(ref_ptr, padded ? 1 : 0)
    end

    def to_unsafe
      ref_ptr
    end
  end
end
