import Foundation

public enum CalibrationError: Error, Equatable, Sendable {
    case insufficientSamples(collected: Int, required: Int)
}

/// 良い姿勢のフレームを数秒分集め、外れ値に強い中央値で基準値を生成する
public struct CalibrationRecorder: Sendable {
    public let minSamples: Int
    private var samples: [PostureObservation] = []

    public init(minSamples: Int = 4) {
        self.minSamples = max(1, minSamples)
    }

    public var sampleCount: Int {
        samples.count
    }

    public var isReady: Bool {
        samples.count >= minSamples
    }

    public mutating func reset() {
        samples.removeAll(keepingCapacity: true)
    }

    @discardableResult
    public mutating func add(_ observation: PostureObservation) -> Bool {
        guard observation.faceScale != nil, observation.faceCenterY != nil else {
            return false
        }
        samples.append(observation)
        return true
    }

    public func finalize(at now: Date) throws -> PostureBaseline {
        guard samples.count >= minSamples else {
            throw CalibrationError.insufficientSamples(
                collected: samples.count,
                required: minSamples
            )
        }

        let scales = samples.compactMap(\.faceScale)
        let centerYs = samples.compactMap(\.faceCenterY)
        let pitches = samples.compactMap(\.facePitchDeg)
        let rolls = samples.compactMap(\.faceRollDeg)
        let yaws = samples.compactMap(\.faceYawDeg)
        let ratios = samples.compactMap(\.headToShoulderRatio)
        let shoulderTilts = samples.compactMap(\.shoulderTiltDeg)

        let minimumOptionalSamples = max(2, samples.count / 2)

        return PostureBaseline(
            faceScale: Self.median(of: scales) ?? 0.2,
            faceCenterY: Self.median(of: centerYs) ?? 0.5,
            facePitchDeg: Self.median(of: pitches) ?? 0.0,
            faceRollDeg: Self.median(of: rolls) ?? 0.0,
            faceYawDeg: Self.median(of: yaws),
            headToShoulderRatio: ratios.count >= minimumOptionalSamples ? Self.median(of: ratios) : nil,
            shoulderTiltDeg: shoulderTilts.count >= minimumOptionalSamples ? Self.median(of: shoulderTilts) : nil,
            calibratedAt: now,
            sampleCount: samples.count
        )
    }

    static func median(of values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 {
            return sorted[mid]
        } else {
            return (sorted[mid - 1] + sorted[mid]) * 0.5
        }
    }
}
