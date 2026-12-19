require "../spec_helper"

{% if env("UING_NATIVE_GUI_TESTS") == "1" %}
  describe UIng::Image do
    before_all { UIng.init }
    after_all { UIng.uninit }
    after_each { UIng.on_error(nil) }

    it "preserves logical dimensions when copying and frees each image independently" do
      image = UIng::Image.new(12.5, 7.5) do
        append(Bytes.new(25 * 15 * 4), 25, 15, 25 * 4)
      end
      image.size.should eq({12.5, 7.5})
      image.width.should eq(12.5)
      image.height.should eq(7.5)

      pixels = Bytes.new(50 * 30 * 4)
      image.append(pixels.to_unsafe, 50, 30, 50 * 4)
      image.size.should eq({12.5, 7.5})

      copy = image.copy
      clone = image.clone
      copy.to_unsafe.should_not eq(image.to_unsafe)
      clone.to_unsafe.should_not eq(image.to_unsafe)
      clone.to_unsafe.should_not eq(copy.to_unsafe)
      image.free

      copy.size.should eq({12.5, 7.5})
      clone.size.should eq({12.5, 7.5})
      expect_raises(Exception, /already been released/) { image.size }
      expect_raises(Exception, /already been released/) { image.clone }
    ensure
      clone.try &.free
      copy.try &.free
      image.try &.free
    end

    it "frees an Image when its configuration block raises" do
      escaped = nil
      expect_raises(Exception, "image configuration failed") do
        UIng::Image.new(width: 1, height: 1) do |image|
          escaped = image
          append(Bytes[255, 0, 0, 255], 1, 1, 4)
          raise "image configuration failed"
        end
      end

      image = escaped.should_not be_nil
      expect_raises(Exception, /already been released/) { image.to_unsafe }
      image.free
    end
  end
{% end %}
