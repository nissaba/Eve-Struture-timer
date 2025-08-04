//
//  DebugLogger.swift
//  Eve Struture timer
//
//  Created by Pascale on 2026-03-09.
//

import Foundation

/// A lightweight logger that only outputs to the console in DEBUG builds.
///
/// All logging calls are completely stripped from Release builds by the compiler,
/// preventing sensitive information (tokens, errors, user data) from being exposed
/// in production console output.
///
/// Usage:
/// ```
/// Log.info("Calendar event saved")
/// Log.error("Failed to fetch: \(error)")
/// Log.debug("Token prefix: \(token.prefix(10))")
/// ```
enum Log {
    /// Logs an informational message. Only prints in DEBUG builds.
    /// - Parameters:
    ///   - message: The message to log (autoclosure for lazy evaluation).
    ///   - file: The source file (auto-filled).
    ///   - line: The line number (auto-filled).
    static func info(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        print("ℹ️ [\(filename):\(line)] \(message())")
        #endif
    }

    /// Logs a debug-level message. Only prints in DEBUG builds.
    /// - Parameters:
    ///   - message: The message to log (autoclosure for lazy evaluation).
    ///   - file: The source file (auto-filled).
    ///   - line: The line number (auto-filled).
    static func debug(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        print("🔍 [\(filename):\(line)] \(message())")
        #endif
    }

    /// Logs an error message. Only prints in DEBUG builds.
    /// - Parameters:
    ///   - message: The message to log (autoclosure for lazy evaluation).
    ///   - file: The source file (auto-filled).
    ///   - line: The line number (auto-filled).
    static func error(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        print("❌ [\(filename):\(line)] \(message())")
        #endif
    }

    /// Logs a warning message. Only prints in DEBUG builds.
    /// - Parameters:
    ///   - message: The message to log (autoclosure for lazy evaluation).
    ///   - file: The source file (auto-filled).
    ///   - line: The line number (auto-filled).
    static func warning(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
        #if DEBUG
        let filename = (file as NSString).lastPathComponent
        print("⚠️ [\(filename):\(line)] \(message())")
        #endif
    }
}
