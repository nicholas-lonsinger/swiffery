import Atlas

// Names `AtlasMaking` spells the types of its values with, for `AtlasReader`.

public typealias Path = Route

public typealias Course = Path

public typealias Count = Int

public typealias Stops<Stop> = Array<Stop>

// swiffery:ignore - declares a typealias whose type is a struct's `Self`, which names the struct
public struct Waymark {
    public typealias Mark = Self
}
