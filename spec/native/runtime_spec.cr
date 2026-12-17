require "../spec_helper"

{% if env("UING_NATIVE_GUI_TESTS") == "1" %}
  module UIng
    def self.async_callback_count_for_spec : Int32
      @@callback_mutex.synchronize { @@async_callbacks.size }
    end

    def self.should_quit_callback_for_spec : Proc(Bool)?
      @@lifecycle_mutex.synchronize do
        @@should_quit_callback_box.try { |data| ::Box(Proc(Bool)).unbox(data) }
      end
    end
  end

  describe UIng do
    it "keeps only the current quit callback until it is cleared or the runtime shuts down" do
      UIng.init do
        UIng.on_should_quit { false }
        UIng.should_quit_callback_for_spec.not_nil!.call.should be_false
        UIng.on_should_quit { true }
        GC.collect
        UIng.should_quit_callback_for_spec.not_nil!.call.should be_true
        UIng.on_should_quit(nil)
        UIng.should_quit_callback_for_spec.should be_nil

        UIng.on_should_quit { true }
      end
      UIng.should_quit_callback_for_spec.should be_nil
    end

    it "keeps queued callbacks and timers alive until their final dispatch" do
      calls = [] of Symbol
      UIng.init do
        UIng.main_steps
        UIng.queue_main { calls << :queue }
        UIng.timer(1) do
          calls << :timer
          false
        end
        UIng.async_callback_count_for_spec.should eq(2)
        GC.collect
        deadline = Time.instant + 5.seconds
        until UIng.async_callback_count_for_spec == 0
          UIng.main_step(false)
          raise "timed out waiting for callback release" if Time.instant >= deadline
          sleep 1.millisecond
        end
        calls.size.should eq(2)
        calls.should contain(:queue)
        calls.should contain(:timer)
      end
    end

    it "releases pending callbacks and stops timers during shutdown" do
      called = false
      timer = UIng.init do
        UIng.queue_main { called = true }
        UIng.timer(60.seconds) { called = true }
      end
      timer.stopped?.should be_true
      called.should be_false
      UIng.async_callback_count_for_spec.should eq(0)
    end
  end
{% end %}
