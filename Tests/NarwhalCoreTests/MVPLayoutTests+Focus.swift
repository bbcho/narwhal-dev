import CoreGraphics
import Testing
@testable import NarwhalCore

extension MVPLayoutTests {
    @Test("External focus records the focused window without changing layout state")
    func externalFocusRecordsFocusedWindowOnly() throws {
        let display = DisplayID(raw: 1)
        let space = SpaceID(raw: 1)
        let first = WindowID(raw: 1)
        let second = WindowID(raw: 2)
        let tree = pushIntoTree(second, .right, pushIntoTree(first, .left, .void))
        let world = World(
            displays: [display: self.display(display, x: 0, width: 1200)],
            activeSpace: space,
            spaces: [
                space: SpaceState(
                    id: space,
                    displays: [display: DisplaySpaceState(displayID: display, tree: tree, floating: [second])],
                    focused: first
                )
            ],
            windows: [
                first: metadata(for: first),
                second: metadata(for: second)
            ],
            windowDisplay: [
                first: display,
                second: display
            ],
            windowConstraints: [second: WindowConstraints(minWidth: 500)],
            pendingRules: [second: .forceFloat],
            config: .default
        )

        let next = try requireWorld(apply(.windowFocusedExternally(second), to: world), "Expected focus to succeed")

        #expect(next.spaces[space]?.focused == second)
        #expect(next.spaces[space]?.displays == world.spaces[space]?.displays)
        #expect(next.displays == world.displays)
        #expect(next.windows == world.windows)
        #expect(next.windowDisplay == world.windowDisplay)
        #expect(next.windowConstraints == world.windowConstraints)
        #expect(next.pendingRules == world.pendingRules)
        #expect(next.config == world.config)
    }

    @Test("Focus cycle follows observed window frame order")
    func focusCycleFollowsWindowFrameOrder() throws {
        let display = DisplayID(raw: 1)
        let space = SpaceID(raw: 1)
        let topLeft = WindowID(raw: 1)
        let topRight = WindowID(raw: 2)
        let bottomLeft = WindowID(raw: 3)
        let world = World(
            displays: [display: self.display(display, x: 0, width: 1200)],
            activeSpace: space,
            spaces: [
                space: SpaceState(
                    id: space,
                    displays: [display: DisplaySpaceState(displayID: display, tree: .void, floating: [topLeft, topRight, bottomLeft])],
                    focused: topLeft
                )
            ],
            windows: [
                topLeft: metadata(for: topLeft, frame: CGRect(x: 0, y: 0, width: 100, height: 100)),
                topRight: metadata(for: topRight, frame: CGRect(x: 300, y: 0, width: 100, height: 100)),
                bottomLeft: metadata(for: bottomLeft, frame: CGRect(x: 0, y: 300, width: 100, height: 100))
            ],
            windowDisplay: [
                topLeft: display,
                topRight: display,
                bottomLeft: display
            ],
            windowConstraints: [topRight: WindowConstraints(minWidth: 500)],
            pendingRules: [bottomLeft: .forceFloat],
            config: .default
        )

        #expect(cycledFocusTarget(in: world, direction: .next) == topRight)
        #expect(cycledFocusTarget(in: world, direction: .previous) == bottomLeft)
    }

    @Test("Focus cycle uses one representative window per app bundle")
    func focusCycleUsesOneRepresentativeWindowPerAppBundle() throws {
        let display = DisplayID(raw: 1)
        let space = SpaceID(raw: 1)
        let firefoxA = WindowID(raw: 1)
        let firefoxB = WindowID(raw: 2)
        let chromeA = WindowID(raw: 3)
        let chromeB = WindowID(raw: 4)
        let terminal = WindowID(raw: 5)
        let world = World(
            displays: [display: self.display(display, x: 0, width: 1400)],
            activeSpace: space,
            spaces: [
                space: SpaceState(
                    id: space,
                    displays: [
                        display: DisplaySpaceState(
                            displayID: display,
                            tree: .void,
                            floating: [firefoxA, firefoxB, chromeA, chromeB, terminal]
                        )
                    ],
                    focused: firefoxB
                )
            ],
            windows: [
                firefoxA: metadata(for: firefoxA, bundleID: "org.mozilla.firefox", frame: CGRect(x: 0, y: 0, width: 100, height: 100)),
                firefoxB: metadata(for: firefoxB, bundleID: "org.mozilla.firefox", frame: CGRect(x: 20, y: 20, width: 100, height: 100)),
                chromeA: metadata(for: chromeA, bundleID: "com.google.Chrome", frame: CGRect(x: 300, y: 0, width: 100, height: 100)),
                chromeB: metadata(for: chromeB, bundleID: "com.google.Chrome", frame: CGRect(x: 320, y: 20, width: 100, height: 100)),
                terminal: metadata(for: terminal, bundleID: "com.apple.Terminal", frame: CGRect(x: 600, y: 0, width: 100, height: 100))
            ],
            windowDisplay: [
                firefoxA: display,
                firefoxB: display,
                chromeA: display,
                chromeB: display,
                terminal: display
            ],
            windowSpace: [
                firefoxA: space,
                firefoxB: space,
                chromeA: space,
                chromeB: space,
                terminal: space
            ],
            observedVisibleWindows: [
                WorkspaceKey(displayID: display, spaceID: space): [firefoxA, firefoxB, chromeA, chromeB, terminal]
            ],
            windowConstraints: [:],
            pendingRules: [:],
            config: .default
        )

        let candidates = focusCycleWindows(in: world, focusedWindowID: firefoxB).map(\.id)
        let cycle = focusCycleCandidates(windows: focusCycleWindows(in: world, focusedWindowID: firefoxB), from: firefoxB, direction: .next)

        #expect(candidates == [firefoxB, chromeA, terminal])
        #expect(cycle == [chromeA, terminal, firefoxB])
    }
}
