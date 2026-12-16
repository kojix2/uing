require "../spec_helper"

module SpecSupport
  # Simulate the native tree without passing fake pointers to libui-ng.
  class DetachableControl < UIng::Control
    property parent : UIng::Control?

    def initialize
      @ref_ptr = Pointer(UIng::LibUI::Button).null
    end

    def to_unsafe
      ref_ptr
    end
  end

  module SingleChild
    getter? native_child_cleared = false
    @child : DetachableControl?

    def parent : UIng::Control?
      nil
    end

    def child : UIng::Control?
      @child unless released?
    end

    def set_native_child(control : UIng::Control?) : Nil
      @child.try &.parent = nil
      @child = control.as(DetachableControl?)
      @child.try &.parent = self
      @native_child_cleared = control.nil?
    end

    def destroy_native : Nil
    end
  end

  class DetachableWindow < UIng::Window
    include SingleChild

    def initialize
      @ref_ptr = Pointer(UIng::LibUI::Window).null
    end
  end

  class DetachableGroup < UIng::Group
    include SingleChild

    def initialize
      @ref_ptr = Pointer(UIng::LibUI::Group).null
    end
  end

  class DetachableGrid < UIng::Grid
    getter? native_child_deleted = false

    def initialize
      @ref_ptr = Pointer(UIng::LibUI::Grid).null
    end

    def parent : UIng::Control?
      nil
    end

    def adopt(child : DetachableControl) : Nil
      child.parent = self
    end

    def delete_native_child(child : UIng::Control) : Nil
      child.parent = nil if child.is_a?(DetachableControl)
      @native_child_deleted = true
    end
  end

  module IndexedChildren
    property parent : UIng::Control?
    getter native_delete_calls = 0
    getter native_deleted_index : Int32?
    getter child_refs = [] of DetachableControl

    def adopt(child : DetachableControl) : Nil
      child_refs << child
      child.parent = self
    end

    def child_at(index : Int32) : UIng::Control?
      child_refs[index]? if index >= 0
    end

    def delete_native_child(index : Int32) : Nil
      child_refs.delete_at(index).parent = nil
      @native_delete_calls += 1
      @native_deleted_index = index
    end
  end

  class DetachableTab < UIng::Tab
    include IndexedChildren

    def initialize
      @ref_ptr = Pointer(UIng::LibUI::Tab).null
    end

    def num_pages : Int32
      child_refs.size
    end
  end
end
