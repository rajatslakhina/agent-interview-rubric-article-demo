import Foundation

public enum LoadError: Error, Hashable, Sendable {
    case emptyFile(String)
    case invalidJSON(String, String)
}

/// Decodes the JSON files the command-line checker and the demo read.
/// Empty input is an error, never an empty result.
public enum RubricFiles {
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data, name: String) throws -> T {
        guard !data.isEmpty else { throw LoadError.emptyFile(name) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw LoadError.invalidJSON(name, String(describing: error))
        }
    }

    public static func load<T: Decodable>(_ type: T.Type, at url: URL) throws -> T {
        try decode(T.self, from: Data(contentsOf: url), name: url.lastPathComponent)
    }
}
