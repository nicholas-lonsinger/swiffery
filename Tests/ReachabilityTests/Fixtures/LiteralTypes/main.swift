let half = 1
let ratio = 1.5
let flag = true
let text = "ab"
let cluster = "🇺🇸"
let scalar = "a"
let color = #colorLiteral(red: 1, green: 0, blue: 0, alpha: 1)
let image = #imageLiteral(resourceName: "icon")

let typed: (Double, Float, Flag, Substring, Character, Unicode.Scalar, Color, Image) = (
    half, ratio, flag, text, cluster, scalar, color, image
)
print(typed.0 / 2, typed.2.value, typed.6.red, typed.7.name, Scoped.half())
