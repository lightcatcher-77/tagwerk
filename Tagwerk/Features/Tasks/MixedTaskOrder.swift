import Foundation

/// Erhält lokale Erinnerungspositionen, übernimmt die Aufgabenfolge aber aus SwiftData.
enum MixedTaskOrder {
    static func arrange<T>(_ values: [T], savedIDs: [String], id: (T) -> String,
                           isTask: (T) -> Bool) -> [T] {
        let indexed = Dictionary(uniqueKeysWithValues: values.map { (id($0), $0) })
        let saved = savedIDs.compactMap { indexed[$0] }
        let used = Set(saved.map(id))
        let layout = saved + values.filter { !used.contains(id($0)) }
        var tasks = values.filter(isTask).makeIterator()
        return layout.map { isTask($0) ? tasks.next()! : $0 }
    }
}
