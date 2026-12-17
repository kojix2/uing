require "./control"

module UIng
  # Note: The name Box is already taken by Crystal's built-in class Box.

  # Why not use HorizontalBox and VerticalBox?
  # For consistency with the libui C API naming convention,
  # we use a single Box class with orientation parameter.
  # This matches the libui functions like `uiBoxAppend`, `uiBoxSetPadded`, etc.

  class Box < Control
    block_constructor

    @ref_ptr : Pointer(LibUI::Box)

    def initialize(orientation : Orientation | Symbol, padded : Bool = false)
      value = orientation.is_a?(Symbol) ? Orientation.parse(orientation.to_s) : orientation
      @ref_ptr = case value
                 when .horizontal?
                   LibUI.new_horizontal_box
                 when .vertical?
                   LibUI.new_vertical_box
                 else
                   raise ArgumentError.new("Unsupported box orientation: #{value}")
                 end
      self.padded = true if padded
      register_control
    end

    # Returns the child at a zero-based index, or nil if unavailable.
    # Hidden children keep their positions.
    def child_at(index : Int32) : Control?
      ptr = ref_ptr? || return
      ControlRegistry.lookup(LibUI.box_child_at(ptr, index))
    end

    def delete(child : Control)
      if index = (0...num_children).find { |i| child_at(i).same?(child) }
        delete(index)
      else
        raise "Box does not contain child"
      end
    end

    def append(control, stretchy : Bool = false) : Nil
      control.check_can_move(self)
      LibUI.box_append(ref_ptr, UIng.to_control(control), stretchy)
    end

    # For DSL style
    def append(stretchy : Bool = false, &block : -> Control) : Nil
      control = block.call
      append(control, stretchy)
    end

    def num_children : Int32
      LibUI.box_num_children(ref_ptr)
    end

    def delete(index : Int32) : Nil
      if index < 0 || index >= num_children
        raise IndexError.new("Index out of bounds")
      end

      delete_native_child(index)
    end

    protected def delete_native_child(index : Int32) : Nil
      LibUI.box_delete(ref_ptr, index)
    end

    def padded? : Bool
      LibUI.box_padded(ref_ptr) != 0
    end

    def padded=(padded : Bool) : Nil
      LibUI.box_set_padded(ref_ptr, padded ? 1 : 0)
    end

    def to_unsafe
      ref_ptr
    end
  end
end
