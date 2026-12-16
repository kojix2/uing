require "../spec_helper"

{% if env("UING_NATIVE_GUI_TESTS") == "1" %}
  describe UIng::Tab do
    before_all { UIng.init }
    after_all { UIng.uninit }
    after_each { UIng.on_error(nil) }

    it "sees the updated child and parent during synchronous selection callbacks" do
      tab = UIng::Tab.new
      first = UIng::Label.new("first")
      second = UIng::Label.new("second")
      events = [] of {UIng::Control?, UIng::Control?}
      tab.on_selected do |index|
        events << {tab.child_at(index), first.parent}
      end
      tab.append("first", first)
      tab.append("second", second)
      tab.selected = 0
      tab.child_at(1).should be(second)
      events.should_not be_empty
      events.each do |page, parent|
        page.should be(first)
        parent.should be(tab)
      end
      events.clear
      tab.delete(0)
      events.should_not be_empty
      events.each do |page, parent|
        page.should be(second)
        parent.should be_nil
      end
      tab.child_at(0).should be(second)
    ensure
      tab.try &.destroy
      first.try { |control| control.destroy unless control.released? || control.parent }
      second.try { |control| control.destroy unless control.released? || control.parent }
    end

    it "applies margins to the original page when a callback appends another page" do
      tab = UIng::Tab.new
      first = UIng::Label.new("first")
      second = UIng::Label.new("second")
      tab.on_selected do |_index|
        tab.append("second", second) if tab.num_pages == 1
      end
      tab.append("first", first, margined: true)
      tab.child_at(1).should be(second)
      tab.margined?(0).should be_true
      tab.margined?(1).should be_false
    ensure
      tab.try &.destroy
      first.try { |control| control.destroy unless control.released? || control.parent }
      second.try { |control| control.destroy unless control.released? || control.parent }
    end

    it "inserts a Tab page between existing pages and applies its margins" do
      tab = UIng::Tab.new
      first = UIng::Label.new("first")
      last = UIng::Label.new("last")
      middle = UIng::Label.new("middle")
      begin
        tab.append("first", first)
        tab.append("last", last)
        tab.insert_at("middle", index: 1, margined: true) { middle }

        tab.num_pages.should eq(3)
        tab.margined?(1).should be_true
        middle.parent.should be(tab)
        tab.delete(1)
        middle.parent.should be_nil
        first.parent.should be(tab)
        last.parent.should be(tab)
        tab.num_pages.should eq(2)
        middle.destroy
      ensure
        first.destroy unless first.released? || first.parent
        last.destroy unless last.released? || last.parent
        middle.destroy unless middle.released? || middle.parent
        tab.destroy
      end
      first.released?.should be_true
      last.released?.should be_true
    end
  end
{% end %}
