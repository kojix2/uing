require "../spec_helper"

{% if env("UING_NATIVE_GUI_TESTS") == "1" %}
  private def attach_tree(window : UIng::Window)
    box = UIng::Box.new(:vertical)
    group = UIng::Group.new("group")
    tab = UIng::Tab.new
    form = UIng::Form.new
    label = UIng::Label.new("value")
    window.child = box
    box.append(group)
    group.child = tab
    tab.append("page", form)
    form.append("row", label)
    label.hide
    {box, group, tab, form, label}.map(&.object_id)
  end

  describe "native container ownership" do
    before_all { UIng.init }
    after_all { UIng.uninit }

    it "recovers the original wrappers through the native tree after GC" do
      window = UIng::Window.new("Ownership", 320, 200)
      ids = attach_tree(window)
      GC.collect

      box = window.child.as(UIng::Box)
      group = box.child_at(0).as(UIng::Group)
      tab = group.child.as(UIng::Tab)
      form = tab.child_at(0).as(UIng::Form)
      label = form.child_at(0).as(UIng::Label)
      {box, group, tab, form, label}.map(&.object_id).should eq(ids)
      label.parent.should be(form)
      form.parent.should be(tab)
      tab.parent.should be(group)
      group.parent.should be(box)
      box.parent.should be(window)
      [-1, 1].each do |index|
        box.child_at(index).should be_nil
        tab.child_at(index).should be_nil
        form.child_at(index).should be_nil
      end

      window.destroy
      window.child.should be_nil
      group.child.should be_nil
      box.child_at(0).should be_nil
      tab.child_at(0).should be_nil
      form.child_at(0).should be_nil
    ensure
      window.try &.destroy
    end

    it "reflects replacement, index shifts and reparenting" do
      window = UIng::Window.new("Replacement", 320, 200)
      box = UIng::Box.new(:vertical)
      group = UIng::Group.new("group")
      form = UIng::Form.new
      label = UIng::Label.new("value")
      window.child = label
      window.child = box
      label.parent.should be_nil
      box.append(label)
      box.append(group)
      label.detach
      box.child_at(0).should be(group)
      group.child = label
      group.child = form
      label.parent.should be_nil
      form.append("row", label)
      form.append("next", UIng::Label.new("next"))
      second = form.child_at(1).should_not be_nil
      label.detach
      form.child_at(0).should be(second)
      box.append(label)
      box.child_at(1).should be(label)
      expect_raises(Exception, /already has one/) { form.append("duplicate", label) }
      box.detach
      expect_raises(Exception, /descendants/) { form.append("cycle", box) }
      window.child = box
      expect_raises(Exception, /destroy a child/) { label.destroy }
    ensure
      window.try &.destroy
      box.try { |control| control.destroy unless control.released? || control.parent }
      label.try { |control| control.destroy unless control.released? || control.parent }
    end

    it "rejects direct destruction when the native parent has no Crystal wrapper" do
      box = UIng::LibUI.new_vertical_box
      label = UIng::Label.new("value")
      UIng::LibUI.box_append(box, label.to_unsafe.as(Pointer(UIng::LibUI::Control)), 0)
      expect_raises(Exception, /not registered/) { label.destroy }
      label.released?.should be_false
    ensure
      UIng::LibUI.control_destroy(box.as(Pointer(UIng::LibUI::Control))) if box
    end
  end
{% end %}
