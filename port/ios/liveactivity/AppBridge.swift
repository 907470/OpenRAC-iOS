// SPDX-License-Identifier: GPL-3.0-or-later
// C entry points the Objective-C++ launcher calls to run the disc-import Live Activity.
import ActivityKit
import Foundation

@_cdecl("openrac_activity_start")
public func openrac_activity_start(_ title: UnsafePointer<CChar>) {
    guard #available(iOS 16.2, *), ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    let state = ImportAttributes.ContentState(line: "Starting…", done: false, failed: false)
    _ = try? Activity.request(attributes: ImportAttributes(title: String(cString: title)),
                              content: .init(state: state, staleDate: nil))
}

@_cdecl("openrac_activity_update")
public func openrac_activity_update(_ line: UnsafePointer<CChar>) {
    guard #available(iOS 16.2, *) else { return }
    let state = ImportAttributes.ContentState(line: String(cString: line), done: false, failed: false)
    Task {
        for activity in Activity<ImportAttributes>.activities {
            await activity.update(.init(state: state, staleDate: nil))
        }
    }
}

@_cdecl("openrac_activity_end")
public func openrac_activity_end(_ line: UnsafePointer<CChar>, _ failed: Bool) {
    guard #available(iOS 16.2, *) else { return }
    let state = ImportAttributes.ContentState(line: String(cString: line), done: true, failed: failed)
    Task {
        for activity in Activity<ImportAttributes>.activities {
            await activity.end(.init(state: state, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(600)))
        }
    }
}
