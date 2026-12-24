extends RefCounted

enum { POP, GLASS, CHEESE, PEEL, GUN, MAGNET, PASS, COUPON }
const NAMES := ["棒棒糖","放大镜","奶酪","香蕉","玩具枪","吸铁石","插队券","折扣券"]
const HINTS := ["防撞 6 秒","持续追踪一件必选品","加速 5 秒","脚下放香蕉皮","向前发射","吸到身后","靠近忙碌的收银台使用","立即加 100 分"]
# 与商品图标共用深青色描边，透明底，HUD 和场景标记共用同一纹理。
const ART := [
	'<path d="M30 34L10 56" stroke-width="10"/><path d="M30 34L10 56" stroke="white" stroke-width="4"/><circle cx="37" cy="25" r="20" fill="#ff6279"/><path d="M37 25c-8 6-10-11 1-10s14 17 2 21-22-8-18-19" fill="none" stroke="#fff7c8" stroke-width="5"/>',
	'<path stroke-width="16" d="M38 38L54 54"/><path stroke="#ffa529" stroke-width="8" d="M38 38L54 54"/><circle cx="26" cy="26" r="20" fill="#71dfef"/><circle cx="26" cy="26" r="13" fill="#b5fcff" stroke="none"/><path d="M15 25q0-8 9-10" fill="none" stroke="white"/>',
	'<path d="M5 33L42 10Q55 14 59 24V47L5 55V33" fill="#ffaa19"/><path d="M5 33L42 10Q55 14 59 24Z" fill="#ffe868"/><g fill="#d87419" stroke="none"><circle cx="44" cy="36" r="5"/><circle cx="20" cy="43" r="4"/><circle cx="41" cy="21" r="3"/></g>',
	'<path d="M43 6l9 2-2 9C67 48 29 68 6 47L8 41Q39 44 42 17Z" fill="#ffcc21"/><path d="M15 47Q43 54 48 26" stroke="#fff59a" fill="none" stroke-width="4"/><path d="M42 17h8"/>',
	'<path d="M10 21L43 17L53 29L30 37L25 55H10L15 36H8Z" fill="#ff7862"/><path d="M11 17L50 12L53 29L10 34Z" fill="#66e1cc"/><path d="M46 12L56 10L60 28L49 30Z" fill="#ffb632"/><path d="M19 24l12-2" stroke="white" stroke-width="4"/>',
	'<path d="M9 11H24V36A8 8 0 0 0 40 36V11H55V36A23 23 0 0 1 9 36Z" fill="#fa5657"/><path d="M9 10H24V23H9ZM40 10H55V23H40Z" fill="#baeafa"/><path d="M16 34q0 12 11 15" fill="none" stroke="#ffb1a3" stroke-width="3"/>',
	'<path d="M5 13H59V25Q48 32 59 39V51H5V39Q16 32 5 25Z" fill="#7de5bc"/><path d="M18 40L27 31L18 22M32 40L41 31L32 22" fill="none"/><path d="M49 17V45" stroke="white" stroke-width="3" stroke-dasharray="4 5"/>',
	'<path d="M5 13H59V25Q48 32 59 39V51H5V39Q16 32 5 25Z" fill="#ffce4e"/><path d="M25 42L40 21" fill="none"/><circle cx="23" cy="24" r="4" fill="#fff"/><circle cx="41" cy="40" r="4" fill="#fff"/>'
]
static var icons: Array[Texture2D] = []

static func icon(id: int) -> Texture2D:
	if icons.is_empty():
		for art in ART:
			var image := Image.new()
			var err := image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 64 64" stroke="#113d42" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">'+art+'</svg>')
			assert(err==OK)
			image.generate_mipmaps()
			icons.append(ImageTexture.create_from_image(image))
	return icons[id]
