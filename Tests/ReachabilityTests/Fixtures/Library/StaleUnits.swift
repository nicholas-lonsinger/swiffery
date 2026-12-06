// The tests compile a file that names this type, then delete the file.
public struct NamedOnlyByADeletedFile {} // expect: unused struct 'NamedOnlyByADeletedFile'
