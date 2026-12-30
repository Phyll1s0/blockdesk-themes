import AppKit

enum MenuTrim {
    // Leave enough space for a temporarily hidden menu to slide back into view.
    static func height(for screen:NSScreen)->CGFloat{
        inset(cutout:screen.safeAreaInsets.top,visibleGap:screen.frame.maxY-screen.visibleFrame.maxY,
              thickness:NSStatusBar.system.thickness)
    }
    static func inset(cutout:CGFloat,visibleGap:CGFloat,thickness:CGFloat)->CGFloat{
        max(0,cutout,visibleGap,thickness).rounded(.up)
    }
}
