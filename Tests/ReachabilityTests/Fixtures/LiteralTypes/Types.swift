struct Flag: ExpressibleByBooleanLiteral {
    let value: Bool

    init(booleanLiteral value: Bool) {
        self.value = value
    }
}

struct Color: _ExpressibleByColorLiteral {
    let red: Float

    init(_colorLiteralRed red: Float, green: Float, blue: Float, alpha: Float) {
        self.red = red
    }
}

struct Image: _ExpressibleByImageLiteral {
    let name: String

    init(imageLiteralResourceName name: String) {
        self.name = name
    }
}

struct FileReference: _ExpressibleByFileReferenceLiteral { // expect: unused struct 'FileReference'
    init(fileReferenceLiteralResourceName name: String) {}
}

// Only code nothing calls writes a file literal.
func unreadFile() { // expect: unused function 'unreadFile()'
    let file = #fileLiteral(resourceName: "data")
    print(file)
}
