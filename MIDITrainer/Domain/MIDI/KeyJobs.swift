import Foundation

/// Jobs he has given to keys of his keyboard. One key does one job.
nonisolated protocol KeyJobs {
    associatedtype Job
    static var keyJobs: [(WritableKeyPath<Self, Int?>, Job)] { get }
}

nonisolated extension KeyJobs {
    var keys: Set<Int> {
        Set(Self.keyJobs.compactMap { self[keyPath: $0.0] })
    }

    /// What a key does, or nil for a key that has no job here.
    func action(ofKey key: Int) -> Job? {
        Self.keyJobs.first { self[keyPath: $0.0] == key }?.1
    }

    mutating func release(_ key: Int?, from job: WritableKeyPath<Self, Int?>) {
        guard let key else { return }
        for (other, _) in Self.keyJobs where other != job && self[keyPath: other] == key {
            self[keyPath: other] = nil
        }
    }

    /// These jobs without the ones whose key is among `taken`.
    func yielding(_ taken: Set<Int>) -> Self {
        var jobs = self
        for (job, _) in Self.keyJobs where jobs[keyPath: job].map(taken.contains) == true {
            jobs[keyPath: job] = nil
        }
        return jobs
    }
}
