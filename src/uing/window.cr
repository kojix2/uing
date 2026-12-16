require "./control"
require "./drop"

module UIng
  class Window < Control
    include Drop::Target
    block_constructor

    @borrowed : Bool = false # Flag to track if the window is borrowed

    # Store callback boxes to prevent GC collection
    @on_position_changed_box : Pointer(Void)?
    @on_content_size_changed_box : Pointer(Void)?
    @on_closing_box : Pointer(Void)?
    @on_focus_changed_box : Pointer(Void)?

    @toolbar_ref : Toolbar? # The attached toolbar is freed with this window

    protected def initialize(@ref_ptr : Pointer(LibUI::Window), borrowed : Bool = true)
      @borrowed = borrowed
      register_control
    end

    def initialize(title, width, height, menubar = false, margined : Bool = false)
      @ref_ptr = LibUI.new_window(title, width, height, menubar ? 1 : 0)
      self.margined = true if margined
      register_control
    end

    def destroy : Nil
      return if @borrowed
      super
    end

    protected def after_destroy : Nil
      @drop_handler = nil
      @drop_context = nil
      if toolbar = @toolbar_ref
        toolbar.__detached_by__(self)
        toolbar.free
      end
      @toolbar_ref = nil
      @on_position_changed_box = nil
      @on_content_size_changed_box = nil
      @on_closing_box = nil
      @on_focus_changed_box = nil
    end

    protected def set_native_drop_handler(formats : LibC::UInt, handler : LibUI::DropHandler*, data : Void*) : LibUI::DropStatus
      LibUI.window_set_drop_handler(ref_ptr, formats, handler, data)
    end

    def delete(child : Control)
      unless self.child.same?(child)
        raise "Window does not contain child"
      end
      self.child = nil
    end

    def title : String?
      str_ptr = LibUI.window_title(ref_ptr)
      UIng.string_from_pointer(str_ptr)
    end

    def title=(title : String) : Nil
      LibUI.window_set_title(ref_ptr, title)
    end

    def position : {Int32, Int32}
      LibUI.window_position(ref_ptr, out x, out y)
      {x, y}
    end

    def set_position(x : Int32, y : Int32) : Nil
      LibUI.window_set_position(ref_ptr, x, y)
    end

    def content_size : {Int32, Int32}
      LibUI.window_content_size(ref_ptr, out width, out height)
      {width, height}
    end

    def set_content_size(width : Int32, height : Int32) : Nil
      LibUI.window_set_content_size(ref_ptr, width, height)
    end

    def fullscreen? : Bool
      LibUI.window_fullscreen(ref_ptr) != 0
    end

    def fullscreen=(fullscreen : Bool) : Nil
      LibUI.window_set_fullscreen(ref_ptr, fullscreen ? 1 : 0)
    end

    def focused? : Bool
      LibUI.window_focused(ref_ptr) != 0
    end

    def borderless? : Bool
      LibUI.window_borderless(ref_ptr) != 0
    end

    def borderless=(borderless : Bool) : Nil
      LibUI.window_set_borderless(ref_ptr, borderless ? 1 : 0)
    end

    def child=(control : Control?) : Nil
      check_available
      control.try &.check_can_move(self)
      set_native_child(control)
    end

    # Returns the attached child, or nil when empty or pending destruction.
    def child : Control?
      return if released?
      ControlRegistry.lookup(LibUI.window_child(ref_ptr))
    end

    def child(&block : -> Control)
      control = block.call
      self.child = control
    end

    protected def set_native_child(control : Control?) : Nil
      child = control ? UIng.to_control(control) : Pointer(LibUI::Control).null
      LibUI.window_set_child(ref_ptr, child)
    end

    # Aliases for `child=` and `child { ... }`.
    def set_child(control : Control) : Nil
      self.child = control
    end

    def set_child(&block : -> Control)
      child(&block)
    end

    def toolbar : Toolbar?
      check_available
      @toolbar_ref
    end

    # Builds a Toolbar before attaching it; the block keeps its outer receiver.
    def toolbar(&block : -> Toolbar) : Nil
      check_available
      self.toolbar = block.call
    end

    def toolbar=(toolbar : Toolbar) : Nil
      check_available
      return if @toolbar_ref.same?(toolbar)
      toolbar.__ensure_attachable__(self)
      previous_toolbar = @toolbar_ref
      set_native_toolbar(toolbar.to_unsafe)
      previous_toolbar.try &.__detached_by__(self)
      @toolbar_ref = toolbar
      toolbar.__attached_by__(self)
    end

    def toolbar=(toolbar : Nil) : Nil
      check_available
      return unless previous_toolbar = @toolbar_ref
      set_native_toolbar(Pointer(LibUI::Toolbar).null)
      @toolbar_ref = nil
      previous_toolbar.__detached_by__(self)
    end

    protected def set_native_toolbar(toolbar : Pointer(LibUI::Toolbar)) : Nil
      LibUI.window_set_toolbar(ref_ptr, toolbar)
    end

    def margined? : Bool
      LibUI.window_margined(ref_ptr) != 0
    end

    def margined=(margined : Bool) : Nil
      LibUI.window_set_margined(ref_ptr, margined ? 1 : 0)
    end

    def resizeable? : Bool
      LibUI.window_resizeable(ref_ptr) != 0
    end

    def resizeable=(resizeable : Bool) : Nil
      LibUI.window_set_resizeable(ref_ptr, resizeable ? 1 : 0)
    end

    # libui spells this "resizeable"; provide the standard spelling as an alias.
    def resizable? : Bool
      resizeable?
    end

    def resizable=(resizable : Bool) : Nil
      self.resizeable = resizable
    end

    def on_position_changed(&block : (Int32, Int32) -> Nil)
      check_available
      wrapper = -> : Nil {
        x, y = position
        block.call(x, y)
      }
      if boxed_data = (@on_position_changed_box = ::Box.box(wrapper))
        LibUI.window_on_position_changed(
          ref_ptr,
          ->(_sender, data) : Nil {
            begin
              data_as_callback = ::Box(typeof(wrapper)).unbox(data)
              data_as_callback.call
            rescue e
              UIng.handle_callback_error(e, "Window on_position_changed")
            end
          },
          boxed_data
        )
      end
    end

    def on_content_size_changed(&block : (Int32, Int32) -> Nil)
      check_available
      wrapper = -> : Nil {
        x, y = content_size
        block.call(x, y)
      }
      if boxed_data = (@on_content_size_changed_box = ::Box.box(wrapper))
        LibUI.window_on_content_size_changed(
          ref_ptr,
          ->(_sender, data) : Nil {
            begin
              data_as_callback = ::Box(typeof(wrapper)).unbox(data)
              data_as_callback.call
            rescue e
              UIng.handle_callback_error(e, "Window on_content_size_changed")
            end
          },
          boxed_data
        )
      end
    end

    def on_closing(&block : -> Bool)
      check_available
      wrapper = -> : Bool {
        handle_closing(block)
      }
      if boxed_data = (@on_closing_box = ::Box.box(wrapper))
        LibUI.window_on_closing(
          ref_ptr,
          ->(_sender, data) : LibC::Int {
            begin
              data_as_callback = ::Box(typeof(wrapper)).unbox(data)
              data_as_callback.call ? 1 : 0
            rescue e
              UIng.handle_callback_error(e, "Window on_closing")
              0 # Default to not closing on error
            end
          },
          boxed_data
        )
      end
    end

    protected def handle_closing(block : -> Bool) : Bool
      return false unless block.call
      # libui-ng calls uiControlDestroy() after this callback returns. Reflect
      # that commitment immediately, while retaining callback boxes until the
      # uiControlOnDestroyed notification transitions us to Destroyed.
      mark_destroy_pending
    end

    def on_focus_changed(&block : Bool -> Nil)
      check_available
      wrapper = -> : Nil { block.call(focused?) }
      if boxed_data = (@on_focus_changed_box = ::Box.box(wrapper))
        LibUI.window_on_focus_changed(
          ref_ptr,
          ->(_sender, data) : Nil {
            begin
              data_as_callback = ::Box(typeof(wrapper)).unbox(data)
              data_as_callback.call
            rescue e
              UIng.handle_callback_error(e, "Window on_focus_changed")
            end
          },
          boxed_data
        )
      end
    end

    def open_file : String?
      str_ptr = LibUI.open_file(ref_ptr)
      UIng.string_from_pointer(str_ptr)
    end

    # Returns selected file paths, or nil when canceled or the dialog fails.
    def open_files : Array(String)?
      UIng.strings_from_pointer(LibUI.open_files(ref_ptr))
    end

    def open_folder : String?
      str_ptr = LibUI.open_folder(ref_ptr)
      UIng.string_from_pointer(str_ptr)
    end

    # Returns selected folder paths, or nil when canceled or the dialog fails.
    def open_folders : Array(String)?
      UIng.strings_from_pointer(LibUI.open_folders(ref_ptr))
    end

    def save_file : String?
      str_ptr = LibUI.save_file(ref_ptr)
      UIng.string_from_pointer(str_ptr)
    end

    def msg_box(title : String, description : String) : Nil
      LibUI.msg_box(ref_ptr, title, description)
    end

    def msg_box_error(title : String, description : String) : Nil
      LibUI.msg_box_error(ref_ptr, title, description)
    end

    # Clears the callback; equivalent to `on_position_changed(nil)`.
    def clear_on_position_changed : Nil
      LibUI.window_on_position_changed(ref_ptr, ->(_sender, _data) : Nil { }, Pointer(Void).null)
      @on_position_changed_box = nil
    end

    def on_position_changed(callback : Nil) : Nil
      clear_on_position_changed
    end

    # Clears the callback; equivalent to `on_content_size_changed(nil)`.
    def clear_on_content_size_changed : Nil
      LibUI.window_on_content_size_changed(ref_ptr, ->(_sender, _data) : Nil { }, Pointer(Void).null)
      @on_content_size_changed_box = nil
    end

    def on_content_size_changed(callback : Nil) : Nil
      clear_on_content_size_changed
    end

    # Clears the callback; equivalent to `on_closing(nil)`.
    def clear_on_closing : Nil
      LibUI.window_on_closing(ref_ptr, ->(_sender, _data) : LibC::Int { 0_i32 }, Pointer(Void).null)
      @on_closing_box = nil
    end

    def on_closing(callback : Nil) : Nil
      clear_on_closing
    end

    # Clears the callback; equivalent to `on_focus_changed(nil)`.
    def clear_on_focus_changed : Nil
      LibUI.window_on_focus_changed(ref_ptr, ->(_sender, _data) : Nil { }, Pointer(Void).null)
      @on_focus_changed_box = nil
    end

    def on_focus_changed(callback : Nil) : Nil
      clear_on_focus_changed
    end

    def to_unsafe
      ref_ptr
    end
  end
end
