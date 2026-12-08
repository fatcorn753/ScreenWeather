import AppKit
import CoreGraphics

struct WindowTopSurface: Sendable {
    let windowID: CGWindowID
    /// Local view X range (clamped to visible non-occluded segments)
    let segments: [ClosedRange<CGFloat>]
    /// Local view Y of the window's top edge (AppKit coordinate: bottom = 0, top = height)
    let topY: CGFloat
    /// Full local frame of the window (used to anchor snow accumulation)
    let frame: CGRect
}

final class WindowTracker {
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    /// Returns visible top edges of normal application windows for the given screen, in the screen's local coordinates.
    func visibleTopSurfaces(for screen: NSScreen) -> [WindowTopSurface] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        let screenFrame = screen.frame

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        // Windows are ordered front-to-back.
        var occluders: [CGRect] = []
        var surfaces: [WindowTopSurface] = []

        for info in infoList {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  pid != ownPID else {
                continue
            }

            // Layer 0 is normal application windows
            let layer = info[kCGWindowLayer as String] as? Int ?? -1
            guard layer == 0 else { continue }

            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1.0
            guard alpha > 0.05 else { continue }

            guard let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }

            // Ignore tiny utility / hidden windows
            guard cgRect.width >= 120, cgRect.height >= 60 else { continue }

            // Convert CG global coordinates (top-left origin) -> AppKit global (bottom-left origin)
            let appKitRect = CGRect(
                x: cgRect.origin.x,
                y: primaryHeight - cgRect.origin.y - cgRect.height,
                width: cgRect.width,
                height: cgRect.height
            )

            // Skip windows not intersecting this screen
            guard appKitRect.intersects(screenFrame) else { continue }

            // Convert to screen-local coordinates
            let localRect = CGRect(
                x: appKitRect.origin.x - screenFrame.origin.x,
                y: appKitRect.origin.y - screenFrame.origin.y,
                width: appKitRect.width,
                height: appKitRect.height
            )

            // Skip fullscreen / near-fullscreen backdrop windows whose top is at the very top of the screen
            let topY = localRect.maxY
            let isAtScreenTop = topY >= screenFrame.height - 28

            if !isAtScreenTop && topY > 12 {
                // Clip the top edge segment [minX, maxX] against any window in front of it
                let clampedMinX = max(0, localRect.minX)
                let clampedMaxX = min(screenFrame.width, localRect.maxX)

                if clampedMaxX - clampedMinX >= 24 {
                    var visibleSegments: [ClosedRange<CGFloat>] = [clampedMinX...clampedMaxX]

                    for occ in occluders {
                        // Does the front window cover this topY line?
                        if occ.minY <= topY + 2 && occ.maxY >= topY - 2 {
                            visibleSegments = subtract(range: occ.minX...occ.maxX, from: visibleSegments)
                            if visibleSegments.isEmpty { break }
                        }
                    }

                    // Keep segments at least 16pt wide
                    visibleSegments = visibleSegments.filter { ($0.upperBound - $0.lowerBound) >= 16 }

                    if !visibleSegments.isEmpty {
                        let winID = info[kCGWindowNumber as String] as? CGWindowID ?? 0
                        surfaces.append(WindowTopSurface(
                            windowID: winID,
                            segments: visibleSegments,
                            topY: topY,
                            frame: localRect
                        ))
                    }
                }
            }

            occluders.append(localRect)
        }

        return surfaces
    }

    /// Returns true if the frontmost non-desktop application currently occupies a native fullscreen space on this display.
    func isFullscreenAppActive(on screen: NSScreen) -> Bool {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return false }
        guard let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              frontPID != ownPID else { return false }
        let screenFrame = screen.frame
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        for info in infoList {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == frontPID else { continue }
            let layer = info[kCGWindowLayer as String] as? Int ?? -1
            guard layer == 0 else { continue }
            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            if owner == "Window Server" || owner == "Dock" || owner == "Finder" { continue }
            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1.0
            guard alpha > 0.5 else { continue }

            guard let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }

            let appKitRect = CGRect(
                x: cgRect.origin.x,
                y: primaryHeight - cgRect.origin.y - cgRect.height,
                width: cgRect.width,
                height: cgRect.height
            )

            // Only treat as fullscreen if the frontmost app covers the entire display INCLUDING the menu bar strip
            if abs(appKitRect.origin.x - screenFrame.origin.x) <= 1,
               abs(appKitRect.origin.y - screenFrame.origin.y) <= 1,
               appKitRect.width >= screenFrame.width - 1,
               appKitRect.height >= screenFrame.height - 1 {
                return true
            }
        }
        return false
    }

    private func subtract(range cut: ClosedRange<CGFloat>, from ranges: [ClosedRange<CGFloat>]) -> [ClosedRange<CGFloat>] {
        var result: [ClosedRange<CGFloat>] = []
        for r in ranges {
            if cut.upperBound <= r.lowerBound || cut.lowerBound >= r.upperBound {
                result.append(r)
            } else {
                if cut.lowerBound > r.lowerBound {
                    result.append(r.lowerBound...cut.lowerBound)
                }
                if cut.upperBound < r.upperBound {
                    result.append(cut.upperBound...r.upperBound)
                }
            }
        }
        return result
    }
}
