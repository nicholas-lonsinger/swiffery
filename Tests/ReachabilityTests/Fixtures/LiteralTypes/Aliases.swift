// The default type of each kind of literal the module writes where nothing else fixes its type, which the compiler
// looks up by name at file scope: no source names them.
typealias IntegerLiteralType = Double
typealias FloatLiteralType = Float
typealias BooleanLiteralType = Flag
typealias StringLiteralType = Substring
typealias ExtendedGraphemeClusterType = Character
typealias UnicodeScalarType = Unicode.Scalar
typealias _ColorLiteralType = Color
typealias _ImageLiteralType = Image
typealias _FileReferenceLiteralType = FileReference // expect: unused typealias '_FileReferenceLiteralType'

// The compiler does not look in a type.
enum Scoped {
    typealias IntegerLiteralType = Int // expect: unused typealias 'IntegerLiteralType'

    static func half() -> Double {
        let value = 1
        return value / 2
    }
}
