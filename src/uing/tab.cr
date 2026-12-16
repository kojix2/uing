require "./control"

module UIng
  class Tab < Control
    block_constructor

    # Store callback box to prevent GC collection
    @on_selected_box : Pointer(Void)?

    def initialize
      @ref_ptr = LibUI.new_tab
      register_control
    end

    protected def after_destroy : Nil
      @on_selected_box = nil
    end

    def append(name : String, control, margined : Bool = false) : Nil
      control.check_can_move(self)
      LibUI.tab_append(ref_ptr, name, UIng.to_control(control))
      apply_margin(control, num_pages - 1) if margined && !released?
    end

    # For DSL style
    def append(name : String, margined : Bool = false, &block : -> Control) : Nil
      control = block.call
      append(name, control, margined)
    end

    def insert_at(name : String, index : Int32, control, margined : Bool = false) : Nil
      check_insert_index(index)
      control.check_can_move(self)
      LibUI.tab_insert_at(ref_ptr, name, index, UIng.to_control(control))
      apply_margin(control, index) if margined && !released?
    end

    # Inserts the Control returned by the block at the specified page index.
    def insert_at(name : String, index : Int32, margined : Bool = false, &block : -> Control) : Nil
      control = block.call
      insert_at(name, index, control, margined)
    end

    def delete(index : Int32) : Nil
      check_page_index(index)
      delete_native_child(index)
    end

    protected def delete_native_child(index : Int32) : Nil
      LibUI.tab_delete(ref_ptr, index)
    end

    # Returns the child at a zero-based index, or nil if unavailable.
    # Hidden children and unselected pages keep their positions.
    def child_at(index : Int32) : Control?
      return if released?
      ControlRegistry.lookup(LibUI.tab_child_at(ref_ptr, index))
    end

    private def index_of(child : Control) : Int32?
      (0...num_pages).find { |i| child_at(i).same?(child) }
    end

    # on_selected may have moved or removed the page during the native call.
    private def apply_margin(child : Control, expected_index : Int32) : Nil
      index = child_at(expected_index).same?(child) ? expected_index : index_of(child)
      set_margined(index, true) if index
    end

    def delete(child : Control)
      if index = index_of(child)
        delete(index)
      else
        raise "Tab does not contain child"
      end
    end

    def num_pages : Int32
      LibUI.tab_num_pages(ref_ptr)
    end

    def margined?(index : Int32) : Bool
      check_page_index(index)
      LibUI.tab_margined(ref_ptr, index) != 0
    end

    def set_margined(index : Int32, margined : Bool) : Nil
      check_page_index(index)
      LibUI.tab_set_margined(ref_ptr, index, margined ? 1 : 0)
    end

    def selected : Int32
      LibUI.tab_selected(ref_ptr)
    end

    def selected=(index : Int32) : Nil
      LibUI.tab_set_selected(ref_ptr, index)
    end

    def on_selected(&block : Int32 -> Nil) : Nil
      check_available
      wrapper = -> : Nil {
        idx = selected
        block.call(idx)
      }
      @on_selected_box = ::Box.box(wrapper)
      if boxed_data = @on_selected_box
        LibUI.tab_on_selected(
          ref_ptr,
          ->(_sender, data) : Nil {
            begin
              data_as_callback = ::Box(typeof(wrapper)).unbox(data)
              data_as_callback.call
            rescue e
              UIng.handle_callback_error(e, "Tab on_selected")
            end
          },
          boxed_data
        )
      end
    end

    # Clears the callback; equivalent to `on_selected(nil)`.
    def clear_on_selected : Nil
      LibUI.tab_on_selected(ref_ptr, ->(_sender, _data) : Nil { }, Pointer(Void).null)
      @on_selected_box = nil
    end

    def on_selected(callback : Nil) : Nil
      clear_on_selected
    end

    def to_unsafe
      ref_ptr
    end

    private def check_insert_index(index : Int32) : Nil
      if index < 0 || index > num_pages
        raise IndexError.new("Index out of bounds")
      end
    end

    private def check_page_index(index : Int32) : Nil
      if index < 0 || index >= num_pages
        raise IndexError.new("Index out of bounds")
      end
    end
  end
end
