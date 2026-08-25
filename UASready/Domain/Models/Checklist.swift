//
//  Checklist.swift
//  UASready
//
//  Ported from domain/model/Checklist.kt
//

import Foundation

enum ChecklistCategory: String, Codable, Sendable {
    case preflight = "PREFLIGHT"
    case launch = "LAUNCH"
    case postflight = "POSTFLIGHT"
    case custom = "CUSTOM"

    var title: String {
        switch self {
        case .preflight: return "Aircraft Preflight"
        case .launch: return "Launch Readiness"
        case .postflight: return "Postflight Inspection"
        case .custom: return "Custom Reference"
        }
    }
}

struct ChecklistItem: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    var description: String = ""
    var isCritical: Bool = false
}

struct ChecklistGroup: Identifiable, Codable, Sendable {
    let id: String
    let category: ChecklistCategory
    let title: String
    var subtitle: String = "Read-only operational checklist reference"
    let items: [ChecklistItem]

    static let defaultChecklists: [ChecklistGroup] = [
        ChecklistGroup(
            id: "preflight_default", category: .preflight,
            title: "Aircraft Preflight Inspection",
            items: [
                ChecklistItem(id: "pf_1", title: "Airframe & Hull", description: "Inspect fuselage, arms, landing gear, and fasteners for micro-fractures", isCritical: true),
                ChecklistItem(id: "pf_2", title: "Propellers & Hubs", description: "Verify secure attachment, no nicks/chips, free spinning", isCritical: true),
                ChecklistItem(id: "pf_3", title: "Battery & Terminals", description: "Check cell balance, charge >= 90%, secure latching, clean contacts", isCritical: true),
                ChecklistItem(id: "pf_4", title: "Gimbal & Payload", description: "Remove gimbal clamp, inspect lens clarity, verify pan/tilt travel", isCritical: true),
                ChecklistItem(id: "pf_5", title: "Sensors & Obstacle Avoidance", description: "Clean optical and infrared sensors, inspect vision sensors", isCritical: false),
                ChecklistItem(id: "pf_6", title: "MicroSD & Storage", description: "Confirm high-speed V30 card inserted and adequate free capacity", isCritical: false),
                ChecklistItem(id: "pf_7", title: "Ground Controller & Antennas", description: "Check controller battery >= 80%, orient antennas at 90 degrees", isCritical: true),
                ChecklistItem(id: "pf_8", title: "Firmware & Calibration", description: "Verify firmware matches team standards; compass/IMU healthy", isCritical: true)
            ]
        ),
        ChecklistGroup(
            id: "launch_default", category: .launch,
            title: "Launch & Takeoff Protocol",
            items: [
                ChecklistItem(id: "l_1", title: "Takeoff / Landing Zone", description: "Clear 20ft radius of unauthorized personnel and overhead obstacles", isCritical: true),
                ChecklistItem(id: "l_2", title: "GNSS Lock & Satellites", description: "Confirm >= 10 GNSS satellites locked with strong signal quality", isCritical: true),
                ChecklistItem(id: "l_3", title: "Home Point & RTH Altitude", description: "Verify home point matches launch pad; RTH altitude set above obstacles", isCritical: true),
                ChecklistItem(id: "l_4", title: "Visual Observer & Crew Brief", description: "Brief VO on scan sectors, communication protocols, and abort criteria", isCritical: false),
                ChecklistItem(id: "l_5", title: "Airspace & Frequency Scan", description: "Scan visual airspace for manned aircraft; monitor local CTAF/air traffic", isCritical: true),
                ChecklistItem(id: "l_6", title: "Motor Arm & Hover Test", description: "Arm motors, execute 10-second hover at 10ft AGL, verify telemetry response", isCritical: true)
            ]
        ),
        ChecklistGroup(
            id: "postflight_default", category: .postflight,
            title: "Postflight Inspection & Secure",
            items: [
                ChecklistItem(id: "post_1", title: "Motor Disarm & Power Down", description: "Confirm motors fully stopped before approaching; power off aircraft first", isCritical: true),
                ChecklistItem(id: "post_2", title: "Battery Temperature & Storage", description: "Inspect battery for swelling or excessive heat; store in LiPo safe container", isCritical: true),
                ChecklistItem(id: "post_3", title: "Propeller & Motor Inspection", description: "Check motor heat and spin resistance; inspect leading edges for debris", isCritical: false),
                ChecklistItem(id: "post_4", title: "Sensor & Gimbal Lock", description: "Reinstall gimbal protector clamp and lens covers", isCritical: false),
                ChecklistItem(id: "post_5", title: "Mission Data & Logs Extraction", description: "Transfer media and telemetry logs to department repository", isCritical: false),
                ChecklistItem(id: "post_6", title: "Log Discrepancies", description: "Record flight hours and log any hardware or flight anomalies", isCritical: true)
            ]
        )
    ]
}

struct EmergencyProcedure: Identifiable, Codable, Sendable {
    var id: Int { stepNumber }
    let stepNumber: Int
    let title: String
    let description: String
    var isCriticalWarning: Bool = false

    static let defaultProcedures: [EmergencyProcedure] = [
        EmergencyProcedure(stepNumber: 1, title: "Return to Home (RTH)", description: "In case of signal loss, low battery, or other emergencies, use the Return to Home function. The drone will automatically return to its takeoff point. This function should be pre-set before flight."),
        EmergencyProcedure(stepNumber: 2, title: "Emergency Landing", description: "If you encounter an issue that requires immediate landing, slowly descend to a safe location. Be mindful of people, animals, and obstacles in the landing area."),
        EmergencyProcedure(stepNumber: 3, title: "Battery Issues", description: "If the battery level becomes critically low during flight, land as soon as safely possible. Avoid depleting the battery completely, as it may lead to a loss of control.", isCriticalWarning: true),
        EmergencyProcedure(stepNumber: 4, title: "Signal Loss", description: "If you lose the control signal, stay calm. The drone should automatically initiate the Return to Home process if it can't re-establish a connection within a set time."),
        EmergencyProcedure(stepNumber: 5, title: "Obstacle Collision", description: "If your drone collides with an obstacle, assess the situation. If the drone is still operational, carefully navigate it back and land. If control is lost, use the RTH feature if possible."),
        EmergencyProcedure(stepNumber: 6, title: "Weather Changes", description: "If you encounter unexpected bad weather, such as high winds or rain, return and land the drone immediately to avoid loss of control or damage."),
        EmergencyProcedure(stepNumber: 7, title: "Avoid Water", description: "If flying near water and facing an emergency, do everything possible to avoid landing in water, as this can severely damage the drone."),
        EmergencyProcedure(stepNumber: 8, title: "Firmware/Software Glitches", description: "If you experience technical issues related to firmware or software, try to safely land the drone. Avoid complex maneuvers until you can troubleshoot the issue on the ground."),
        EmergencyProcedure(stepNumber: 9, title: "Emergency Evasive Action", description: "Established flight regulations can be violated in an emergency situation if doing so will prevent an inflight emergency.", isCriticalWarning: true),
        EmergencyProcedure(stepNumber: 10, title: "Post-Incident Inspection", description: "After any emergency or hard landing, thoroughly inspect your drone for damage before the next flight. Any drone that has experienced a \"crash\" should be sent to the UAS coordinator for inspection.")
    ]
}
