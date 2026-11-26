import Foundation

extension Sequence where Element: Sendable {
    func forEachConcurrently<Value: Sendable>(
        limit: Int,
        _ work: @escaping @Sendable (Element) async -> Value,
        receive: (Element, Value) -> Void
    ) async {
        await withTaskGroup(of: (Element, Value).self) { group in
            var pending = makeIterator()
            func startNext() {
                guard let element = pending.next() else { return }
                group.addTask { (element, await work(element)) }
            }
            for _ in 0..<limit { startNext() }
            while let (element, value) = await group.next() {
                receive(element, value)
                startNext()
            }
        }
    }
}
