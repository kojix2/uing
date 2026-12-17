module UIng
  # Returns the build identifier reported by the linked libui-ng library.
  # This is diagnostic information, not a complete ABI compatibility check.
  def self.libui_version : String
    String.new(LibUI.version)
  end

  # Mutex for thread-safe access to callbacks
  @@callback_mutex = Mutex.new

  # libui-ng requires exactly one matching uninit for every successful init.
  # Keep that contract on the Crystal side so an accidental duplicate uninit
  # cannot enter a backend after its global state has been released.
  @@lifecycle_mutex = Mutex.new
  @@initialized = false

  # uiInitOptions is not used (but it is required)
  # See https://github.com/libui-ng/libui-ng/issues/208
  @@init_options = Pointer(LibUI::InitOptions).malloc
  # Set Size field for future libui-ng compatibility (currently unused)
  @@init_options.value.size = LibC::SizeT.new(sizeof(LibUI::InitOptions))

  # The keys keep the boxed data alive. A timer also needs to be stopped
  # when shutdown cancels it before the next tick.
  @@async_callbacks = {} of Pointer(Void) => Timer?

  # Storage for on_should_quit callback (libui-ng supports only one callback)
  @@should_quit_callback_box : Pointer(Void)?

  # Keep a process-lifetime callback available while replacing a user callback
  # during shutdown. This also protects applications linked against an older
  # libui-ng that does not reset uiOnShouldQuit() during uiUninit().
  DEFAULT_SHOULD_QUIT_CALLBACK = ->(_data : Pointer(Void)) : LibC::Int { 0_i32 }

  def self.init : Nil
    @@lifecycle_mutex.synchronize do
      raise RuntimeError.new("UIng is already initialized") if @@initialized

      str_ptr = LibUI.init(@@init_options)
      unless str_ptr.null?
        err = String.new(str_ptr)
        LibUI.free_init_error(str_ptr)
        raise err
      end

      @@initialized = true
    end
  end

  def self.init(&)
    init
    begin
      yield
    ensure
      uninit
    end
  end

  def self.uninit : Nil
    @@lifecycle_mutex.synchronize do
      if @@initialized
        reset_should_quit_callback
        LibUI.uninit

        # Keep teardown atomic with respect to the next init. Otherwise another
        # fiber could initialize libui-ng between native uninit and invalidating
        # wrappers retained from the previous runtime.
        Menu.reset_after_uninit
        @@initialized = false
      end
    end
    nil
  end

  def self.main : Nil
    LibUI.main
  end

  def self.main_steps : Nil
    LibUI.main_steps
  end

  def self.main_step(wait : Bool) : Bool
    LibUI.main_step(wait ? 1 : 0) != 0
  end

  def self.quit : Nil
    LibUI.quit
  end

  private def self.release_async(data : Pointer(Void)) : Nil
    timer = @@callback_mutex.synchronize { @@async_callbacks.delete(data) }
    timer.try &.stop
  end

  private def self.register_async(data : Pointer(Void), timer : Timer? = nil, &) : Nil
    @@lifecycle_mutex.synchronize do
      unless @@initialized
        kind = timer ? "registering a timer" : "queueing a callback"
        raise RuntimeError.new("UIng must be initialized before #{kind}")
      end
      @@callback_mutex.synchronize { @@async_callbacks[data] = timer }
      begin
        yield
      rescue error
        release_async(data)
        raise error
      end
    end
  end

  def self.queue_main(&callback : -> Nil) : Nil
    boxed_data = ::Box.box(callback)
    run = ->(data : Pointer(Void)) : Nil do
      begin
        ::Box(typeof(callback)).unbox(data).call
      rescue e
        UIng.handle_callback_error(e, "UIng.queue_main")
      end
    end
    register_async(boxed_data) do
      if LibUI.queue_main_with_release(run, boxed_data, ->release_async(Pointer(Void))) == 0
        raise "libui-ng rejected the queued callback"
      end
    end
  end

  # Schedules a repeating callback on the UI thread at an interval given in
  # milliseconds. Return `true` to keep running or `false` to stop.
  def self.timer(milliseconds : Int, &callback : -> Bool) : Timer
    unless milliseconds > 0 && milliseconds <= Int32::MAX
      raise ArgumentError.new("timer interval must be between 1 and Int32::MAX milliseconds")
    end

    timer(milliseconds.to_i32.milliseconds, &callback)
  end

  # Schedules a repeating callback on the UI thread. Return `true` to keep
  # running or `false` to stop. The interval is rounded up to whole
  # milliseconds because libui-ng accepts only integer milliseconds.
  def self.timer(interval : Time::Span, &callback : -> Bool) : Timer
    unless interval > Time::Span.zero && interval <= Int32::MAX.milliseconds
      raise ArgumentError.new("timer interval must be positive and at most Int32::MAX milliseconds")
    end
    milliseconds = interval.total_milliseconds.ceil.to_i32

    timer = Timer.__create__(callback)
    boxed_data = ::Box.box(timer)

    tick = ->(data : Pointer(Void)) : LibC::Int do
      ::Box(Timer).unbox(data).__tick__ ? 1_i32 : 0_i32
    end
    register_async(boxed_data, timer) do
      if LibUI.timer_with_release(milliseconds, tick, boxed_data, ->release_async(Pointer(Void))) == 0
        raise "libui-ng rejected the timer"
      end
    end

    timer
  end

  def self.on_should_quit(&callback : -> Bool) : Nil
    boxed_data = ::Box.box(callback)
    # Store in dedicated variable (libui-ng supports only one callback, overwrites previous)
    # Share the lifecycle lock with uninit so a concurrent registration cannot
    # store a new Box in libui-ng after its teardown has cleared the old one.
    @@lifecycle_mutex.synchronize do
      @@callback_mutex.synchronize do
        @@should_quit_callback_box = boxed_data
        LibUI.on_should_quit(->(data) : LibC::Int do
          begin
            data_as_callback = ::Box(typeof(callback)).unbox(data)
            data_as_callback.call ? 1 : 0
          rescue e
            UIng.handle_callback_error(e, "UIng.on_should_quit")
            0
          end
        end, boxed_data)
      end
    end
  end

  # Restores the default behavior of rejecting application-wide quit requests.
  # Equivalent to `on_should_quit(nil)`.
  def self.clear_on_should_quit : Nil
    @@lifecycle_mutex.synchronize { reset_should_quit_callback }
  end

  def self.on_should_quit(callback : Nil) : Nil
    clear_on_should_quit
  end

  private def self.reset_should_quit_callback : Nil
    @@callback_mutex.synchronize do
      LibUI.on_should_quit(DEFAULT_SHOULD_QUIT_CALLBACK, Pointer(Void).null)
      @@should_quit_callback_box = nil
    end
  end

  @[Deprecated("Use `msg_box` on Window instead")]
  def self.msg_box(parent, title, description) : Nil
    LibUI.msg_box(parent, title, description)
  end

  @[Deprecated("Use `msg_box_error` on Window instead")]
  def self.msg_box_error(parent, title, description) : Nil
    LibUI.msg_box_error(parent, title, description)
  end

  # Passing NULL is technically valid and handled by all platforms,
  # but it's considered better practice to provide a parent window
  def self.msg_box(title : String, description : String) : Nil
    LibUI.msg_box(nil, title, description)
  end

  # Passing NULL is technically valid and handled by all platforms,
  # but it's considered better practice to provide a parent window
  def self.msg_box_error(title : String, description : String) : Nil
    LibUI.msg_box_error(nil, title, description)
  end
end
