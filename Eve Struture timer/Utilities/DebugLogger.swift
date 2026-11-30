//
//  DebugLogger.swift
//  Eve Struture timer
//
//  Created by Pascale on 2026-03-09.
//

import Foundation
import os

/// Unified logging via OSLog (`Logger`). Call sites keep using `Log.*`.
///
/// DEBUG builds emit to the system log (Console / Xcode). Release builds strip
/// these calls so tokens and user data are not written to the console.
///
/// Usage:
/// ```
/// Log.info("Calendar event saved")
/// Log.error("Failed to fetch: \(error)")
/// Log.debug("Token prefix: \(token.prefix(10))")
/// ```
enum Log {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "studio.pbeaulac.eve.timers.mac",
        category: "App"
    )

    /// Logs an informational message. Only in DEBUG builds.
    static func info(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        let text = message()
        logger.info("[\(filename, privacy: .public):\(line)] \(text, privacy: .public)")
        #endif
    }

    /// Logs a debug-level message. Only in DEBUG builds.
    static func debug(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        let text = message()
        logger.debug("[\(filename, privacy: .public):\(line)] \(text, privacy: .public)")
        #endif
    }

    /// Logs an error message. Only in DEBUG builds.
    static func error(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        let text = message()
        logger.error("[\(filename, privacy: .public):\(line)] \(text, privacy: .public)")
        #endif
    }

    /// Logs a warning message. Only in DEBUG builds.
    static func warning(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        let text = message()
        logger.warning("[\(filename, privacy: .public):\(line)] \(text, privacy: .public)")
        #endif
    }
}
