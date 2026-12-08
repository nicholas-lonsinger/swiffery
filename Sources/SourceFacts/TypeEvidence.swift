internal import SwiftSyntax

/// What the source shows of a type: a type as written, or where the index records the declaration whose written type
/// it is.
public indirect enum TypeEvidence: Sendable, Hashable, Codable {
    /// A tuple type, or the type of a tuple expression: each element's label and type.
    case tuple([TupleElement])
    case optional(TypeEvidence)
    case array(TypeEvidence)
    /// A type written by its name, where the index records a reference to the declaration it names: the last name of a
    /// qualified name, generic arguments aside.
    case named(Position)
    /// The type of the value named here, where the index records a reference to what it names: a variable's or
    /// property's written type, or a type named as the value its static members are named on.
    case variable(at: Position)
    /// The written result type of the function or method the index records a reference to here.
    case result(at: Position)
    /// The type of a member: the written type of the variable or property the index records a reference to at its
    /// name, or, where it records none, its base's element of that label.
    case member(MemberName)
    /// The type an optional of this type wraps.
    case unwrapped(TypeEvidence)
    /// The element type of an array of this type.
    case element(TypeEvidence)
    /// The type of this type, `T.Type`.
    case metatype(TypeEvidence)
    /// The type of a name an `#if` block among statements may bind otherwise than the code before the block does,
    /// under a configuration that compiles a clause binding it.
    case rebound
    /// A type the source does not show.
    case unknown

    public struct TupleElement: Sendable, Hashable, Codable {
        public let label: String?
        public let type: TypeEvidence
    }
}

/// A member named after a `.`, in a key path's property component, or unqualified in a type's body.
public struct MemberName: Sendable, Hashable, Codable {
    /// Where the index places a reference to it: after the `$` of a projection's `$name`.
    public let position: Position
    public let name: String
    public let access: Access

    /// How the code reaches the member.
    public enum Access: Sendable, Hashable, Codable {
        /// After the `.` at `dot`, on a value of the type `base` shows, or in a type, on that type. Where a
        /// `@dynamicMemberLookup` subscript taking a key path reaches the member, the index records the subscript at
        /// the `.`.
        case dot(Position, base: TypeEvidence)
        /// In a key path's property component, on a value of the type `base` shows. The index records no
        /// `@dynamicMemberLookup` subscript a component goes through.
        case keyPathComponent(base: TypeEvidence)
        /// Unqualified, where no binding visible there hides a member of the name: a member of one of the types that
        /// the declarations and extensions whose names are at these positions declare or extend, those the name is
        /// written in, innermost first.
        case unqualified(in: [Position])
    }
}

extension TypeSyntax {
    /// The type as written; where it names a type, where the index records the reference to it.
    func evidence(_ locations: Locations) -> TypeEvidence {
        if let tuple = self.as(TupleTypeSyntax.self) {
            if tuple.elements.count == 1, let only = tuple.elements.first, only.firstName == nil, only.ellipsis == nil {
                return only.type.evidence(locations)
            }
            return .tuple(
                tuple.elements.map { element in
                    TypeEvidence.TupleElement(
                        label: element.firstName?.boundName, type: element.type.evidence(locations))
                })
        }
        if let optional = self.as(OptionalTypeSyntax.self) {
            return .optional(optional.wrappedType.evidence(locations))
        }
        if let array = self.as(ArrayTypeSyntax.self) {
            return .array(array.element.evidence(locations))
        }
        if let attributed = self.as(AttributedTypeSyntax.self) {
            return attributed.baseType.evidence(locations)
        }
        if let identifier = self.as(IdentifierTypeSyntax.self) {
            return .named(locations.position(of: identifier.name))
        }
        if let member = self.as(MemberTypeSyntax.self) {
            return .named(locations.position(of: member.name))
        }
        if let metatype = self.as(MetatypeTypeSyntax.self), metatype.metatypeSpecifier.tokenKind == .keyword(.Type) {
            return .metatype(metatype.baseType.evidence(locations))
        }
        return .unknown
    }
}

extension MemberAccessExprSyntax {
    func memberName(on base: TypeEvidence, _ locations: Locations) -> MemberName {
        MemberName(
            position: locations.memberPosition(declName), name: declName.baseName.name,
            access: .dot(locations.position(of: period), base: base))
    }
}
