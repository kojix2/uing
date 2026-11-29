require "../../src/uing"

UIng.init

handler = UIng::Area::Handler.new
area = UIng::Area.new(handler)

title = "Michael Ende (1929-1995) The Neverending Story"

str1 = "  At last Ygramul sensed that something was coming toward " +
       "her. With the speed of lightning, she turned about, confronting " +
       "Atreyu with an enormous steel-blue face. Her single eye had a " +
       "vertical pupil, which stared at Atreyu with inconceivable malignancy. "

str2 = "  A cry of fear escaped Bastian. "

str3 = "  A cry of terror passed through the ravine and echoed from " +
       "side to side. Ygramul turned her eye to left and right, to see if " +
       "someone else had arrived, for that sound could not have been " +
       "made by the boy who stood there as though paralyzed with " +
       "horror. "

str4 = "  Could she have heard my cry? Bastion wondered in alarm. " +
       "But that's not possible. "

str5 = "  And then Atreyu heard Ygramuls voice. It was very high " +
       "and slightly hoarse, not at all the right kind of voice for that " +
       "enormous face. Her lips did not move as she spoke. It was the " +
       "buzzing of a great swarm of hornets that shaped itself into " +
       "words. "

ATTR_STR = UIng::Area::AttributedString.new("")

RED_COLOR   = {0.0, 0.5, 0.0, 0.7}
GREEN_COLOR = {0.5, 0.0, 0.25, 0.7}

DEFAULT_FONT = UIng::FontDescriptor.new(
  family: "Georgia",
  size: 13,
  weight: :normal,
  italic: :normal,
  stretch: :normal
)

def append_to_attr_str(attr_str, text, color)
  start = attr_str.len
  attr_str.append_unattributed(text)
  attribute = UIng::Area::Attribute.new_color(*color)
  attr_str.set_attribute(attribute, start, start + text.bytesize)
  attr_str.append_unattributed("\n\n")
end

append_to_attr_str(ATTR_STR, str1, GREEN_COLOR)
append_to_attr_str(ATTR_STR, str2, RED_COLOR)
append_to_attr_str(ATTR_STR, str3, GREEN_COLOR)
append_to_attr_str(ATTR_STR, str4, RED_COLOR)
append_to_attr_str(ATTR_STR, str5, GREEN_COLOR)

handler.draw do |_area, params|
  UIng::Area::Draw::TextLayout.open(
    string: ATTR_STR,
    default_font: DEFAULT_FONT,
    width: params.area_width,
    align: UIng::Area::Draw::TextAlign::Left
  ) do |text_layout|
    params.context.draw_text_layout(text_layout, 0, 0)
  end
end

handler.mouse_event { |_area, _event| }
handler.mouse_crossed { |_area, _left| }
handler.drag_broken { |_area| }
handler.key_event { |_area, _event| false }

box = UIng::Box.new(:vertical)
box.padded = true
box.append area, true

main_window = UIng::Window.new(title, 765, 430)
main_window.margined = true
main_window.child = box

main_window.on_closing do
  ATTR_STR.free
  UIng.quit
  true
end
main_window.show

UIng.main
UIng.uninit
