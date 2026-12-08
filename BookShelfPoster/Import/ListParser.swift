import Foundation

/// Reads book lists from pasted text, or from the CSV and JSON files that
/// Audible library tools (Libation, OpenAudible, Audible Library Extractor)
/// export.
enum ListParser {
    static func parse(_ text: String) -> [ImportEntry] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let entries: [ImportEntry]
        if trimmed.hasPrefix("[") || trimmed.hasPrefix("{"), let fromJSON = parseJSON(trimmed) {
            entries = fromJSON
        } else if let fromTable = parseTable(trimmed) {
            entries = fromTable
        } else {
            entries = trimmed.components(separatedBy: .newlines).compactMap(parseLine)
        }
        var seen = Set<String>()
        return entries.filter { seen.insert(key(for: $0)).inserted }
    }

    private static func key(for entry: ImportEntry) -> String {
        if let asin = entry.asin { return asin }
        return TitleMatching.normalised(entry.title) + "|" + TitleMatching.normalised(entry.author ?? "")
    }

    // MARK: Plain lines

    /// "Title", "Title by Author", "Title - Author", an Audible link, or a
    /// bare product identifier; list bullets and numbering are ignored.
    static func parseLine(_ raw: String) -> ImportEntry? {
        var line = raw.trimmingCharacters(in: .whitespaces)
        line = line.replacingOccurrences(of: #"^(?:[-•*–]|\d+[.)])\s+"#, with: "", options: .regularExpression)
        guard !line.isEmpty else { return nil }

        var asin: String?
        if let range = line.range(of: #"\bB0[0-9A-Z]{8}\b"#, options: .regularExpression) {
            asin = String(line[range])
            if line.lowercased().hasPrefix("http") {
                return ImportEntry(title: "", author: nil, asin: asin, wholeLine: nil)
            }
            line.removeSubrange(range)
            line = line.trimmingCharacters(in: CharacterSet(charactersIn: " ,;|-\t"))
        }
        guard !line.isEmpty else { return ImportEntry(title: "", author: nil, asin: asin, wholeLine: nil) }

        if let range = line.range(of: " by ", options: [.caseInsensitive, .backwards]) {
            return split(line, at: range, asin: asin)
        }
        for separator in ["\t", " — ", " – ", " - "] {
            if let range = line.range(of: separator) { return split(line, at: range, asin: asin) }
        }
        return ImportEntry(title: line, author: nil, asin: asin, wholeLine: nil)
    }

    private static func split(_ line: String, at range: Range<String.Index>, asin: String?) -> ImportEntry {
        let title = line[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
        let author = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty, !author.isEmpty else {
            return ImportEntry(title: line, author: nil, asin: asin, wholeLine: nil)
        }
        return ImportEntry(title: title, author: author, asin: asin,
                           wholeLine: line.replacingOccurrences(of: "\t", with: " "))
    }

    // MARK: Tables

    private static let titleColumns: Set = ["title", "booktitle", "name"]
    private static let authorColumns: Set = ["author", "authors", "authornames", "authorname", "writtenby"]
    private static let asinColumns: Set = ["asin", "audibleproductid", "productid"]

    private static func columnName(_ header: String) -> String {
        header.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Nil unless the first row is a header with a title column.
    static func parseTable(_ text: String) -> [ImportEntry]? {
        guard let headerLine = text.components(separatedBy: .newlines).first else { return nil }
        let delimiter = [",", "\t", ";"].max { a, b in
            headerLine.components(separatedBy: a).count < headerLine.components(separatedBy: b).count
        }!
        let rows = parseDelimited(text, delimiter: Character(delimiter))
        guard let header = rows.first?.map(columnName), header.count > 1,
              let titleIndex = header.firstIndex(where: titleColumns.contains) else { return nil }
        let authorIndex = header.firstIndex(where: authorColumns.contains)
        let asinIndex = header.firstIndex(where: asinColumns.contains)
        return rows.dropFirst().compactMap { row in
            func value(_ index: Int?) -> String? {
                guard let index, index < row.count else { return nil }
                let text = row[index].trimmingCharacters(in: .whitespaces)
                return text.isEmpty ? nil : text
            }
            return entry(title: value(titleIndex), author: value(authorIndex), asin: value(asinIndex))
        }
    }

    private static func entry(title: String?, author: String?, asin: String?) -> ImportEntry? {
        guard title != nil || asin != nil else { return nil }
        return ImportEntry(title: title ?? "", author: author, asin: asin, wholeLine: nil)
    }

    /// Delimited text with quoted fields, doubled quotes and line breaks
    /// inside quotes.
    static func parseDelimited(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var inQuotes = false
        let characters = Array(text)
        var index = 0
        func endRow() {
            row.append(field)
            if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
            row = []
            field = ""
        }
        while index < characters.count {
            let character = characters[index]
            if inQuotes {
                if character == "\"" {
                    if index + 1 < characters.count, characters[index + 1] == "\"" {
                        field.append("\"")
                        index += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(character)
                }
            } else if character == "\"" {
                inQuotes = true
            } else if character == delimiter {
                row.append(field)
                field = ""
            } else if character.isNewline {
                endRow()
            } else {
                field.append(character)
            }
            index += 1
        }
        endRow()
        return rows
    }

    // MARK: JSON

    /// An array of book objects, or an object holding one.
    static func parseJSON(_ text: String) -> [ImportEntry]? {
        guard let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else { return nil }
        let items: [[String: Any]]
        if let array = json as? [[String: Any]] {
            items = array
        } else if let object = json as? [String: Any],
                  let array = object.values.compactMap({ $0 as? [[String: Any]] }).first {
            items = array
        } else {
            return nil
        }
        return items.compactMap { item in
            var fields: [String: Any] = [:]
            for (name, value) in item { fields[columnName(name)] = value }
            func text(_ names: Set<String>) -> String? {
                for name in names.sorted() {
                    if let string = fields[name] as? String, !string.isEmpty { return string }
                    if let strings = fields[name] as? [String], !strings.isEmpty {
                        return strings.joined(separator: ", ")
                    }
                    if let people = fields[name] as? [[String: Any]] {
                        let names = people.compactMap { $0["name"] as? String }
                        if !names.isEmpty { return names.joined(separator: ", ") }
                    }
                }
                return nil
            }
            return entry(title: text(titleColumns), author: text(authorColumns), asin: text(asinColumns))
        }
    }
}
