// Overwatch steering core: pure logic, no iOS dependencies, so it can be unit tested.
// Given the walker's GPS fixes and a target waypoint, decide what (if anything) to say.
// Heading comes from GPS course while walking (works with any headphones, phone in pocket).

import Foundation

public struct Fix {
    public let lat: Double, lon: Double
    public let accuracyM: Double      // horizontal accuracy reported by Core Location
    public let courseDeg: Double?     // direction of travel from GPS, nil when not moving
    public let speedMps: Double
    public let time: Date
}

public struct Waypoint {
    public let name: String
    public let lat: Double, lon: Double
}

public enum Cue: Equatable {
    case onCourse(yards: Int)
    case bear(left: Bool, degrees: Int)     // small correction
    case turn(left: Bool, degrees: Int)     // large correction
    case turnAround
    case walkToGetHeading
    case close(yards: Int)                  // final approach, stop steering finely
    case arrived
    case weakGPS
}

public func distanceM(_ aLat: Double, _ aLon: Double, _ bLat: Double, _ bLon: Double) -> Double {
    let r = 6_371_000.0, p1 = aLat * .pi / 180, p2 = bLat * .pi / 180
    let dp = (bLat - aLat) * .pi / 180, dl = (bLon - aLon) * .pi / 180
    let h = sin(dp/2) * sin(dp/2) + cos(p1) * cos(p2) * sin(dl/2) * sin(dl/2)
    return 2 * r * atan2(sqrt(h), sqrt(1 - h))
}

public func bearingDeg(_ aLat: Double, _ aLon: Double, _ bLat: Double, _ bLon: Double) -> Double {
    let p1 = aLat * .pi / 180, p2 = bLat * .pi / 180, dl = (bLon - aLon) * .pi / 180
    let y = sin(dl) * cos(p2), x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
    return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
}

/// Signed difference target - heading in (-180, 180]. Positive means target is to the right.
public func headingError(heading: Double, target: Double) -> Double {
    var d = (target - heading).truncatingRemainder(dividingBy: 360)
    if d > 180 { d -= 360 }
    if d <= -180 { d += 360 }
    return d
}

public struct SteeringConfig {
    public var deadbandDeg = 15.0       // stay quiet inside this error
    public var bigTurnDeg = 45.0
    public var arriveM = 8.0
    public var closeM = 20.0
    public var maxAccuracyM = 25.0
    public var minSpeedMps = 0.4        // below this, GPS course is meaningless
    public var callEveryM = 70.0        // distance call-outs roughly every 75 yards
    public var repeatCorrectionS = 6.0  // don't nag more often than this
}

public final class Steerer {
    public var target: Waypoint
    public var config = SteeringConfig()
    private var lastSpoken: Date = .distantPast
    private var lastCallDistance: Double = .infinity

    public init(target: Waypoint) { self.target = target }

    /// Returns a cue to speak, or nil to stay quiet.
    public func update(_ f: Fix) -> Cue? {
        if f.accuracyM > config.maxAccuracyM { return throttle(.weakGPS, f.time, every: 30) }
        let d = distanceM(f.lat, f.lon, target.lat, target.lon)
        let yards = Int((d * 1.0936).rounded())
        if d <= config.arriveM { return throttle(.arrived, f.time, every: 30) }
        if d <= config.closeM { return throttle(.close(yards: yards), f.time, every: 10) }
        guard let course = f.courseDeg, f.speedMps >= config.minSpeedMps else {
            return throttle(.walkToGetHeading, f.time, every: 20)
        }
        let err = headingError(heading: course, target: bearingDeg(f.lat, f.lon, target.lat, target.lon))
        let mag = abs(err), right = err > 0
        if mag > 135 { return throttle(.turnAround, f.time, every: config.repeatCorrectionS) }
        if mag > config.bigTurnDeg { return throttle(.turn(left: !right, degrees: Int(mag)), f.time, every: config.repeatCorrectionS) }
        if mag > config.deadbandDeg { return throttle(.bear(left: !right, degrees: Int(mag)), f.time, every: config.repeatCorrectionS) }
        if lastCallDistance == .infinity || lastCallDistance - d >= config.callEveryM {
            lastCallDistance = d
            lastSpoken = f.time
            return .onCourse(yards: yards)
        }
        return nil
    }

    private func throttle(_ c: Cue, _ now: Date, every s: Double) -> Cue? {
        guard now.timeIntervalSince(lastSpoken) >= s else { return nil }
        lastSpoken = now
        return c
    }
}

public func phrase(_ c: Cue, target: String) -> String {
    switch c {
    case .onCourse(let y): return "On course. \(target), \(y) yards."
    case .bear(let l, _): return "Bear \(l ? "left" : "right")."
    case .turn(let l, let deg): return "Turn \(l ? "left" : "right"), about \(deg) degrees."
    case .turnAround: return "Turn around. \(target) is behind you."
    case .walkToGetHeading: return "Walk a few steps so I can get your heading."
    case .close(let y): return "Close. \(target) is about \(y) yards away. Look around."
    case .arrived: return "You've reached \(target)."
    case .weakGPS: return "GPS is weak here. Hold your line for a moment."
    }
}
