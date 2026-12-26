import Foundation

struct Person: Codable, Identifiable {
    let id: String
    let name: String
    let enrolledAt: Date
    var templates: [Data]
    var photoCount: Int { templates.count }
}

/// One search result: an enrolled person and their best score.
struct Match {
    let person: Person
    let score: Float
}

/// Enrolled people on disk: names and palm templates. 1:N search compares a probe with every
/// enrolled template using the SDK's verify.
final class PalmStore: @unchecked Sendable {
    private let file: URL
    private let lock = NSLock()
    private var list: [Person] = []

    init(directory: URL) {
        file = directory.appendingPathComponent("people.json")
        guard let data = try? Data(contentsOf: file),
              let saved = try? JSONDecoder().decode([Person].self, from: data) else { return }
        list = saved.filter { !$0.templates.isEmpty && $0.templates.allSatisfy { $0.count == PalmSdk.templateSize } }
    }

    var people: [Person] { locked { list } }
    var count: Int { locked { list.count } }

    /// Case-insensitive lookup by name.
    func find(name: String) -> Person? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return people.first { $0.name.caseInsensitiveCompare(clean) == .orderedSame }
    }

    /// A name that is already enrolled gets these as extra templates; otherwise a new person.
    @discardableResult
    func enroll(name: String, templates: [Data]) throws -> Person {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return try change { list in
            if let index = list.firstIndex(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
                list[index].templates += templates
                return list[index]
            }
            let person = Person(id: UUID().uuidString, name: clean, enrolledAt: Date(), templates: templates)
            list.append(person)
            return person
        }
    }

    /// Up to `maxResults` people, highest score first. A person's score is their best template's.
    func search(_ probe: Data, maxResults: Int) -> [Match] {
        let scored = people.map { person in
            Match(person: person, score: person.templates.reduce(0) { max($0, PalmSdk.verify(probe, $1)) })
        }
        return Array(scored.sorted { $0.score > $1.score }.prefix(maxResults))
    }

    func delete(_ id: String) throws { try change { list in list.removeAll { $0.id == id } } }

    func clear() throws { try change { list in list.removeAll() } }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// Applies a change only if it can be saved.
    private func change<T>(_ body: (inout [Person]) -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        var updated = list
        let result = body(&updated)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(updated).write(to: file, options: [.atomic, .completeFileProtection])
        list = updated
        return result
    }
}

/// Random display names for new enrollments, such as "Aruzhan 47".
enum Names {
    private static let first = [
        "Aruzhan", "Alikhan", "Aigerim", "Nursultan", "Dana", "Timur", "Madina", "Yerlan",
        "Asel", "Daniyar", "Kamila", "Arman", "Zarina", "Bekzat", "Aliya", "Sanzhar",
        "Alex", "Maria", "David", "Emma", "Lucas", "Sofia", "Leo", "Mia",
    ]

    /// A random name that is not in `taken` (ignoring case), so saving it creates a new person.
    static func random(excluding taken: [String]) -> String {
        let lowered = Set(taken.map { $0.lowercased() })
        while true {
            let name = "\(first.randomElement()!) \(Int.random(in: 10...99))"
            if !lowered.contains(name.lowercased()) { return name }
        }
    }
}
