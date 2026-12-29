import CoreVideo
import Foundation
import PostureCore
import Vision

/// CVPixelBuffer から顔枠・顔角度・上半身骨格ジョイントを抽出する Vision 解析器
public enum VisionPoseAnalyzer {
    private static let minJointConfidence: Float = 0.35
    private static let minWristConfidence: Float = 0.30
    private static let minShoulderWidth: Double = 0.05

    public static func analyze(pixelBuffer: CVPixelBuffer, timestamp: Date) -> PostureObservation {
        autoreleasepool {
            let faceRequest = VNDetectFaceRectanglesRequest()
            let bodyRequest = VNDetectHumanBodyPoseRequest()

            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: .up,
                options: [:]
            )

            do {
                try handler.perform([faceRequest, bodyRequest])
            } catch {
                return PostureObservation(timestamp: timestamp)
            }

            let primaryFace = selectPrimaryFace(from: faceRequest.results ?? [])
            let faceBox = primaryFace.map { rect -> PostureCore.NormalizedRect in
                PostureCore.NormalizedRect(
                    x: Double(rect.boundingBox.origin.x),
                    y: Double(rect.boundingBox.origin.y),
                    width: Double(rect.boundingBox.size.width),
                    height: Double(rect.boundingBox.size.height)
                )
            }

            let faceScale = faceBox.map { sqrt(max(0.0, $0.width * $0.height)) }
            let faceCenterY = faceBox.map(\.midY)
            let faceRollDeg = primaryFace?.roll.map { $0.doubleValue * 180.0 / .pi }
            let facePitchDeg = primaryFace?.pitch.map { $0.doubleValue * 180.0 / .pi }
            let faceYawDeg = primaryFace?.yaw.map { $0.doubleValue * 180.0 / .pi }

            var nosePoint: PostureCore.NormalizedPoint?
            var neckPoint: PostureCore.NormalizedPoint?
            var leftShoulderPoint: PostureCore.NormalizedPoint?
            var rightShoulderPoint: PostureCore.NormalizedPoint?
            var leftWristPoint: PostureCore.NormalizedPoint?
            var rightWristPoint: PostureCore.NormalizedPoint?
            var shoulderMidY: Double?
            var shoulderWidth: Double?
            var shoulderTiltDeg: Double?
            var headToShoulderRatio: Double?

            if let body = bodyRequest.results?.first {
                nosePoint = point(for: .nose, in: body)
                neckPoint = point(for: .neck, in: body)
                leftShoulderPoint = point(for: .leftShoulder, in: body)
                rightShoulderPoint = point(for: .rightShoulder, in: body)
                leftWristPoint = point(for: .leftWrist, in: body, minConfidence: minWristConfidence)
                rightWristPoint = point(for: .rightWrist, in: body, minConfidence: minWristConfidence)

                if let left = leftShoulderPoint, let right = rightShoulderPoint {
                    let width = hypot(right.x - left.x, right.y - left.y)
                    if width >= minShoulderWidth {
                        shoulderWidth = width
                        shoulderMidY = (left.y + right.y) * 0.5

                        // 左→右の順に並べてから角度を求め、±180度付近への折り返しを防ぐ
                        let (p1, p2) = left.x <= right.x ? (left, right) : (right, left)
                        shoulderTiltDeg = atan2(p2.y - p1.y, p2.x - p1.x) * 180.0 / .pi

                        if let noseY = nosePoint?.y ?? faceCenterY {
                            headToShoulderRatio = (noseY - (shoulderMidY ?? noseY)) / width
                        }
                    }
                }
            }

            let overlay = OverlayGeometry(
                faceBox: faceBox,
                nose: nosePoint,
                neck: neckPoint,
                leftShoulder: leftShoulderPoint,
                rightShoulder: rightShoulderPoint,
                leftWrist: leftWristPoint,
                rightWrist: rightWristPoint
            )

            return PostureObservation(
                timestamp: timestamp,
                faceBox: faceBox,
                faceScale: faceScale,
                faceCenterY: faceCenterY,
                faceRollDeg: faceRollDeg,
                facePitchDeg: facePitchDeg,
                faceYawDeg: faceYawDeg,
                shoulderMidY: shoulderMidY,
                shoulderWidth: shoulderWidth,
                shoulderTiltDeg: shoulderTiltDeg,
                headToShoulderRatio: headToShoulderRatio,
                leftWrist: leftWristPoint,
                rightWrist: rightWristPoint,
                overlayPoints: overlay
            )
        }
    }

    /// 複数人が映り込んだ場合、画面中央に近く大きい顔を主対象として選ぶ
    private static func selectPrimaryFace(from faces: [VNFaceObservation]) -> VNFaceObservation? {
        faces.max { lhs, rhs in
            facePriorityScore(lhs) < facePriorityScore(rhs)
        }
    }

    private static func facePriorityScore(_ face: VNFaceObservation) -> Double {
        let area = Double(face.boundingBox.width * face.boundingBox.height)
        let centerDistance = abs(Double(face.boundingBox.midX) - 0.5)
        return area * max(0.2, 1.0 - 0.3 * centerDistance)
    }

    private static func point(
        for jointName: VNHumanBodyPoseObservation.JointName,
        in body: VNHumanBodyPoseObservation,
        minConfidence: Float = minJointConfidence
    ) -> PostureCore.NormalizedPoint? {
        guard let recognized = try? body.recognizedPoint(jointName),
              recognized.confidence >= minConfidence else {
            return nil
        }
        return PostureCore.NormalizedPoint(
            x: Double(recognized.location.x),
            y: Double(recognized.location.y)
        )
    }
}
