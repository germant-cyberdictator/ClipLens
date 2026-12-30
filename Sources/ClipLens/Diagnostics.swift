import os

/// Log messages for finding out why a capture did not work. To watch them:
///
///     log stream --predicate 'subsystem == "com.cliplens.ClipLens"'
///
/// They consist of steps, counts and durations. Never log screen contents,
/// recognized text or typed keys.
let diagnostics = Logger(subsystem: "com.cliplens.ClipLens", category: "capture")
