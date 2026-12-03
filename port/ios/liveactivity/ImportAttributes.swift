// SPDX-License-Identifier: GPL-3.0-or-later
// Shared by the app and its Live Activity extension.
import ActivityKit

struct ImportAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var line: String
        var done: Bool
        var failed: Bool
    }
    var title: String
}
