require "./mpv_bindings"
require "./platform_embedding"

# High-level wrapper for libmpv with cross-platform window embedding
class MPVPlayer
  @mpv : Void*
  @initialized : Bool = false

  # ============================================================================
  # INITIALIZATION
  # ============================================================================

  def initialize
    # Set locale for proper numeric formatting
    LibC.setlocale(LC_NUMERIC, "C")

    @mpv = LibMPV.mpv_create
    if @mpv.null?
      raise "Failed to create MPV context"
    end

    # Set normal logging level
    set_property("msg-level", "all=info")

    # Configure MPV for embedding
    configure_for_embedding
  end

  def initialize_player
    return if @initialized

    result = LibMPV.mpv_initialize(@mpv)
    if result < 0
      raise "Failed to initialize MPV: #{error_string(result)}"
    end
    @initialized = true
  end

  def close : Nil
    handle = @mpv
    return if handle.null?

    @mpv = Pointer(Void).null
    @initialized = false
    LibMPV.mpv_terminate_destroy(handle)
  end

  def finalize
    close
  end

  # ============================================================================
  # WINDOW EMBEDDING
  # ============================================================================

  def embed_in(area : UIng::Area)
    raw_handle = area.handle.address
    setup_platform_embedding(raw_handle)
  end

  private def setup_platform_embedding(raw_handle : UInt64)
    {% if flag?(:darwin) %}
      setup_macos_embedding(raw_handle)
    {% elsif flag?(:windows) %}
      setup_windows_embedding(raw_handle)
    {% else %}
      setup_linux_embedding(raw_handle)
    {% end %}
  end

  # Platform-specific embedding implementations
  {% if flag?(:darwin) %}
    include PlatformEmbedding::MacOS

    private def apply_platform_settings
      apply_macos_settings
    end
  {% elsif flag?(:windows) %}
    include PlatformEmbedding::Windows

    private def apply_platform_settings
      apply_windows_settings
    end
  {% else %}
    include PlatformEmbedding::Linux

    private def apply_platform_settings
      apply_linux_settings
    end
  {% end %}

  # ============================================================================
  # PLAYBACK CONTROL
  # ============================================================================

  def load_file(path : String)
    ensure_initialized

    puts "Loading file: #{path}"
    validate_file_path(path)

    result = LibMPV.mpv_command_async(@mpv, 0_u64, ["loadfile".to_unsafe, path.to_unsafe, Pointer(UInt8).null].to_unsafe)
    if result < 0
      raise "Failed to load file '#{path}': #{error_string(result)}"
    end

    puts "Load command sent successfully"
  end

  def play_pause
    ensure_initialized

    result = LibMPV.mpv_command_async(@mpv, 0_u64, ["cycle".to_unsafe, "pause".to_unsafe, Pointer(UInt8).null].to_unsafe)
    if result < 0
      raise "Failed to toggle play/pause: #{error_string(result)}"
    end
  end

  def toggle_mute
    ensure_initialized

    result = LibMPV.mpv_command_async(@mpv, 0_u64, ["cycle".to_unsafe, "mute".to_unsafe, Pointer(UInt8).null].to_unsafe)
    if result < 0
      raise "Failed to toggle mute: #{error_string(result)}"
    end
  end

  def seek_to(seconds : Int32)
    ensure_initialized

    target = seconds.to_s
    result = LibMPV.mpv_command_async(@mpv, 0_u64, ["seek".to_unsafe, target.to_unsafe, "absolute".to_unsafe, Pointer(UInt8).null].to_unsafe)
    if result < 0
      raise "Failed to seek: #{error_string(result)}"
    end
  end

  def volume=(volume : Int32)
    ensure_initialized

    clamped_volume = volume.clamp(0, 100)
    result = LibMPV.mpv_set_property_string(@mpv, "volume", clamped_volume.to_s)
    if result < 0
      raise "Failed to set volume: #{error_string(result)}"
    end
  end

  def paused? : Bool
    property_flag("pause")
  end

  def muted? : Bool
    property_flag("mute")
  end

  def playback_position_seconds : Int32?
    numeric_property_seconds("time-pos")
  end

  def duration_seconds : Int32?
    numeric_property_seconds("duration")
  end

  def volume : Int32?
    property = get_property_string("volume")
    return unless property

    property.to_f?.try(&.round.to_i)
  end

  # ============================================================================
  # PROPERTY MANAGEMENT
  # ============================================================================

  def observe_property(name : String, format : LibMPV::MPVFormat = LibMPV::MPVFormat::None)
    ensure_initialized

    result = LibMPV.mpv_observe_property(@mpv, 0_u64, name, format)
    if result < 0
      raise "Failed to observe property #{name}: #{error_string(result)}"
    end
  end

  def get_property_string(name : String) : String?
    ensure_initialized

    str_ptr = LibMPV.mpv_get_property_string(@mpv, name)
    return if str_ptr.null?

    str = String.new(str_ptr)
    LibMPV.mpv_free(str_ptr.as(Void*))
    str
  end

  def get_property_async(name : String, format : LibMPV::MPVFormat = LibMPV::MPVFormat::String)
    ensure_initialized

    result = LibMPV.mpv_get_property_async(@mpv, 0_u64, name, format)
    if result < 0
      raise "Failed to get property #{name}: #{error_string(result)}"
    end
  end

  # ============================================================================
  # EVENT HANDLING
  # ============================================================================

  def wait_event(timeout : Float64 = 0.0) : LibMPV::MPVEvent?
    ensure_initialized

    event_ptr = LibMPV.mpv_wait_event(@mpv, timeout)
    return if event_ptr.null?

    event = event_ptr.value
    return if event.event_id == LibMPV::MPVEventID::None

    event
  end

  def process_events(& : LibMPV::MPVEvent -> Nil)
    while event = wait_event(0.0)
      yield event
    end
  end

  # ============================================================================
  # UTILITY METHODS
  # ============================================================================

  def error_string(error_code : Int32) : String
    str_ptr = LibMPV.mpv_error_string(error_code)
    return "Unknown error" if str_ptr.null?
    String.new(str_ptr)
  end

  def event_name(event_id : Int32) : String
    str_ptr = LibMPV.mpv_event_name(event_id)
    return "Unknown event" if str_ptr.null?
    String.new(str_ptr)
  end

  # ============================================================================
  # PRIVATE METHODS
  # ============================================================================

  private def ensure_initialized
    unless @initialized
      raise "MPV player not initialized. Call initialize_player first."
    end
  end

  private def validate_file_path(path : String)
    # For URLs, skip file existence check
    return if path.starts_with?("http://") || path.starts_with?("https://")

    unless File.exists?(path)
      puts "Warning: File does not exist: #{path}"
    end
  end

  private def set_window_id(handle : Int64)
    result = LibMPV.mpv_set_property(@mpv, "wid", LibMPV::MPVFormat::Int64, pointerof(handle))
    if result < 0
      raise "Failed to set window handle: #{error_string(result)}"
    end
  end

  private def set_video_output(driver : String)
    result = LibMPV.mpv_set_property_string(@mpv, "vo", driver)
    if result < 0
      raise "Failed to set video output: #{error_string(result)}"
    end
  end

  private def set_property(name : String, value : String)
    LibMPV.mpv_set_property_string(@mpv, name, value)
  end

  private def property_flag(name : String) : Bool
    property = get_property_string(name)
    return false unless property

    normalized = property.strip.downcase
    normalized == "yes" || normalized == "true"
  end

  private def numeric_property_seconds(name : String) : Int32?
    property = get_property_string(name)
    return unless property

    property.to_f?.try(&.round.to_i)
  end

  # ============================================================================
  # CONFIGURATION
  # ============================================================================

  private def configure_for_embedding
    configure_video_output
    configure_embedding_options
  end

  private def configure_video_output
    {% if flag?(:darwin) %}
      set_property("vo", "gpu")
    {% elsif flag?(:windows) %}
      set_property("vo", "direct3d,gpu,opengl")
    {% else %}
      set_property("vo", "xv,x11")
    {% end %}
  end

  private def configure_embedding_options
    # Disable window decorations and controls
    set_property("input-default-bindings", "no")
    set_property("input-vo-keyboard", "no")
    set_property("osc", "no")

    # Set other embedding-friendly options
    set_property("border", "no")
    set_property("keepaspect", "yes")
    set_property("force-window", "no")
  end
end
